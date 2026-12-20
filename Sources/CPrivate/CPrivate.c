#include "CPrivate.h"
#include <dlfcn.h>
#include <stddef.h>

_Static_assert(sizeof(SLTouch) == 96, "Unexpected contact layout");
_Static_assert(offsetof(SLTouch, normalized) == 32, "Unexpected contact layout");

static CFArrayRef (*mtCreateList)(void);
static void (*mtRegister)(void *, SLContactCallback);
static void (*mtUnregister)(void *, SLContactCallback);
static int (*mtStart)(void *, int);
static int (*mtStop)(void *);
static int (*mtFamily)(void *, int *);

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
        started++;
    }
    devices = list;
    activeCallback = callback;
    return started;
}

void SLMultitouchStop(void) {
    if (!devices) return;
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
