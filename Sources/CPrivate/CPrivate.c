#include "CPrivate.h"
#include <dlfcn.h>
#include <pthread.h>
#include <stddef.h>

_Static_assert(sizeof(SLTouch) == 96, "Unexpected contact layout");
_Static_assert(offsetof(SLTouch, normalized) == 32, "Unexpected contact layout");

static CFArrayRef (*mtCreateList)(void);
static void (*mtRegister)(void *, SLContactCallback);
static void (*mtUnregister)(void *, SLContactCallback);
static int (*mtStart)(void *, int);
static int (*mtStop)(void *);
static int (*mtFamily)(void *, int *);
static int (*mtDeviceID)(void *, uint64_t *);

static CFTypeRef (*actCreate)(uint64_t);
static int (*actOpen)(CFTypeRef);
static int (*actClose)(CFTypeRef);
static int (*actActuate)(CFTypeRef, int32_t, uint32_t, float, float);

#define MAX_MOTORS 8
static struct { void *device; CFTypeRef actuator; } motors[MAX_MOTORS];
static int motorCount;
static pthread_mutex_t motorLock = PTHREAD_MUTEX_INITIALIZER;

static int (*dsGet)(CGDirectDisplayID, float *);
static int (*dsSet)(CGDirectDisplayID, float);
static bool (*dsCan)(CGDirectDisplayID);

static CFArrayRef devices;
static SLContactCallback activeCallback;

static void loadMultitouch(void) {
    static bool loaded;
    if (loaded) return;
    loaded = true;
    void *h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY);
    if (!h) return;
    mtCreateList = dlsym(h, "MTDeviceCreateList");
    mtRegister = dlsym(h, "MTRegisterContactFrameCallback");
    mtUnregister = dlsym(h, "MTUnregisterContactFrameCallback");
    mtStart = dlsym(h, "MTDeviceStart");
    mtStop = dlsym(h, "MTDeviceStop");
    mtFamily = dlsym(h, "MTDeviceGetFamilyID");
    mtDeviceID = dlsym(h, "MTDeviceGetDeviceID");
    actCreate = dlsym(h, "MTActuatorCreateFromDeviceID");
    actOpen = dlsym(h, "MTActuatorOpen");
    actClose = dlsym(h, "MTActuatorClose");
    actActuate = dlsym(h, "MTActuatorActuate");
}

static void loadDisplay(void) {
    static bool loaded;
    if (loaded) return;
    loaded = true;
    void *h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY);
    if (!h) return;
    dsGet = dlsym(h, "DisplayServicesGetBrightness");
    dsSet = dlsym(h, "DisplayServicesSetBrightness");
    dsCan = dlsym(h, "DisplayServicesCanChangeBrightness");
}

static bool isMouse(void *device) {
    int family = 0;
    if (mtFamily) mtFamily(device, &family);
    return family == 112 || family == 113; // Magic Mouse 1 and 2
}

static void openMotor(void *device) {
    uint64_t identifier = 0;
    if (!mtDeviceID || !actCreate || !actOpen || !actClose || !actActuate) return;
    if (mtDeviceID(device, &identifier) != 0) return;
    CFTypeRef actuator = actCreate(identifier);
    if (!actuator) return;
    pthread_mutex_lock(&motorLock);
    if (motorCount < MAX_MOTORS && actOpen(actuator) == 0) {
        motors[motorCount].device = device;
        motors[motorCount].actuator = actuator;
        motorCount++;
    } else {
        CFRelease(actuator);
    }
    pthread_mutex_unlock(&motorLock);
}

static void closeMotors(void) {
    pthread_mutex_lock(&motorLock);
    for (int i = 0; i < motorCount; i++) {
        actClose(motors[i].actuator);
        CFRelease(motors[i].actuator);
    }
    motorCount = 0;
    pthread_mutex_unlock(&motorLock);
}

bool SLHapticTick(void *device, bool strong) {
    bool played = false;
    pthread_mutex_lock(&motorLock);
    for (int i = 0; i < motorCount; i++) {
        if (device && motors[i].device != device) continue;
        // Built-in waveforms: 4 is a medium click, 6 a strong one.
        if (actActuate(motors[i].actuator, strong ? 6 : 4, 0, 0, 0) == 0) played = true;
    }
    pthread_mutex_unlock(&motorLock);
    return played;
}

bool SLMultitouchAvailable(void) {
    loadMultitouch();
    return mtCreateList && mtRegister && mtUnregister && mtStart && mtStop;
}

int SLMultitouchStart(SLContactCallback callback) {
    if (!SLMultitouchAvailable()) return 0;
    SLMultitouchStop();
    CFArrayRef list = mtCreateList();
    if (!list) return 0;
    int started = 0;
    for (CFIndex i = 0; i < CFArrayGetCount(list); i++) {
        void *device = (void *)CFArrayGetValueAtIndex(list, i);
        if (isMouse(device)) continue;
        mtRegister(device, callback);
        mtStart(device, 0);
        openMotor(device);
        started++;
    }
    devices = list;
    activeCallback = callback;
    return started;
}

void SLMultitouchStop(void) {
    if (!devices) return;
    closeMotors();
    for (CFIndex i = 0; i < CFArrayGetCount(devices); i++) {
        void *device = (void *)CFArrayGetValueAtIndex(devices, i);
        if (isMouse(device)) continue;
        mtUnregister(device, activeCallback);
        mtStop(device);
    }
    // The list is deliberately not released: the framework may still deliver a
    // frame that is in flight, and freeing the device under it crashes.
    devices = NULL;
    activeCallback = NULL;
}

bool SLBrightnessAvailable(CGDirectDisplayID display) {
    loadDisplay();
    if (!dsGet || !dsSet) return false;
    return dsCan ? dsCan(display) : true;
}

bool SLBrightnessGet(CGDirectDisplayID display, float *value) {
    loadDisplay();
    return dsGet && dsGet(display, value) == 0;
}

bool SLBrightnessSet(CGDirectDisplayID display, float value) {
    loadDisplay();
    return dsSet && dsSet(display, value) == 0;
}
