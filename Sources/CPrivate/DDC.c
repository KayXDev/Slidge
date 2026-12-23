#include "CPrivate.h"
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <math.h>
#include <pthread.h>
#include <time.h>
#include <unistd.h>

// External monitors are controlled over DDC/CI, the same channel the monitor's
// own menu uses. On Apple silicon the channel is an IOAVService, which Apple
// does not document, so it is resolved with dlsym. Brightness is VCP code 0x10.

typedef CFTypeRef SLAVService;
typedef IOReturn (*SLAVWrite)(SLAVService, uint32_t, uint32_t, void *, uint32_t);
typedef IOReturn (*SLAVRead)(SLAVService, uint32_t, uint32_t, void *, uint32_t);
typedef SLAVService (*SLAVCreate)(CFAllocatorRef, io_service_t);

#define MAX_EXTERNAL 8

typedef struct {
    SLAVService service;
    float percent;
    int max;  // The monitor's own top value. Most use 100, but not all.
} External;

static SLAVWrite avWrite;
static SLAVRead avRead;
static External externals[MAX_EXTERNAL];
static int externalCount;
static time_t lastDiscovery;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;

// Returns true when it has just found monitors, whose values are not known yet.
static bool discover(void) {
    time_t now = time(NULL);
    if (externalCount > 0 || now - lastDiscovery < 5) return false;
    lastDiscovery = now;

    SLAVCreate create = (SLAVCreate)dlsym(RTLD_DEFAULT, "IOAVServiceCreateWithService");
    avWrite = (SLAVWrite)dlsym(RTLD_DEFAULT, "IOAVServiceWriteI2C");
    avRead = (SLAVRead)dlsym(RTLD_DEFAULT, "IOAVServiceReadI2C");
    if (!create || !avWrite || !avRead) return false;

    io_iterator_t iterator = 0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) != KERN_SUCCESS) {
        return false;
    }
    io_service_t entry;
    while ((entry = IOIteratorNext(iterator)) != 0) {
        CFTypeRef location = IORegistryEntryCreateCFProperty(entry, CFSTR("Location"), kCFAllocatorDefault, 0);
        bool external = location && CFGetTypeID(location) == CFStringGetTypeID()
            && CFStringCompare(location, CFSTR("External"), 0) == kCFCompareEqualTo;
        if (external && externalCount < MAX_EXTERNAL) {
            SLAVService service = create(kCFAllocatorDefault, entry);
            if (service) {
                externals[externalCount].service = service;
                externals[externalCount].percent = 50;
                externals[externalCount].max = 100;
                externalCount++;
            }
        }
        if (location) CFRelease(location);
        IOObjectRelease(entry);
    }
    IOObjectRelease(iterator);
    return externalCount > 0;
}

// DDC/CI packets are sent to address 0x37 with 0x51 as the source byte. The
// checksum covers the destination byte 0x6E, the source byte and the payload.
static bool ddcSet(SLAVService service, float percent, int max) {
    int value = (int)lroundf(percent * (float)max / 100.0f);
    uint8_t d[6] = {0x84, 0x03, 0x10, (uint8_t)(value >> 8), (uint8_t)(value & 0xFF), 0};
    d[5] = 0x6E ^ 0x51 ^ d[0] ^ d[1] ^ d[2] ^ d[3] ^ d[4];
    return avWrite(service, 0x37, 0x51, d, 6) == kIOReturnSuccess;
}

static bool ddcGet(SLAVService service, float *percent, int *top) {
    uint8_t request[4] = {0x82, 0x01, 0x10, 0};
    request[3] = 0x6E ^ 0x51 ^ request[0] ^ request[1] ^ request[2];
    if (avWrite(service, 0x37, 0x51, request, 4) != kIOReturnSuccess) return false;
    usleep(50000);
    uint8_t reply[11] = {0};
    if (avRead(service, 0x37, 0, reply, 11) != kIOReturnSuccess) return false;
    // A valid answer is a "VCP feature reply" (0x02) without error, for brightness.
    if (reply[2] != 0x02 || reply[3] != 0x00 || reply[4] != 0x10) return false;
    int max = (reply[6] << 8) | reply[7];
    int current = (reply[8] << 8) | reply[9];
    if (max <= 0) max = 100;
    if (current > max) return false;
    *percent = (float)current * 100.0f / (float)max;
    *top = max;
    return true;
}

// Reads every monitor's current value. Call with the lock held.
static bool readAll(float *value) {
    bool any = false;
    for (int i = 0; i < externalCount; i++) {
        float percent;
        int max;
        if (ddcGet(externals[i].service, &percent, &max)) {
            externals[i].percent = percent;
            externals[i].max = max;
            if (!any && value) *value = percent / 100.0f;
            any = true;
        }
    }
    return any;
}

bool SLExternalBrightnessRefresh(float *value) {
    pthread_mutex_lock(&lock);
    discover();
    bool any = readAll(value);
    pthread_mutex_unlock(&lock);
    return any;
}

void SLExternalBrightnessInvalidate(void) {
    pthread_mutex_lock(&lock);
    for (int i = 0; i < externalCount; i++) CFRelease(externals[i].service);
    externalCount = 0;
    lastDiscovery = 0;
    pthread_mutex_unlock(&lock);
}

static bool adjust(float amount, bool relative) {
    pthread_mutex_lock(&lock);
    // Monitors found in the middle of a slide start from their real value.
    if (discover()) readAll(NULL);
    bool any = false;
    for (int i = 0; i < externalCount; i++) {
        float next = relative ? externals[i].percent + amount * 100.0f : amount * 100.0f;
        if (next < 0) next = 0;
        if (next > 100) next = 100;
        if (ddcSet(externals[i].service, next, externals[i].max)) {
            externals[i].percent = next;
            any = true;
        }
    }
    pthread_mutex_unlock(&lock);
    return any;
}

bool SLExternalBrightnessSet(float value) { return adjust(value, false); }
bool SLExternalBrightnessShift(float delta) { return adjust(delta, true); }
