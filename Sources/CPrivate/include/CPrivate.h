#ifndef CPRIVATE_H
#define CPRIVATE_H

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <stdbool.h>
#include <stdint.h>

// Apple ships no public API for raw trackpad contacts or for the built-in
// display's brightness. Both are resolved with dlopen, so if a future macOS
// removes them the app degrades gracefully instead of failing to launch.

typedef struct { float x, y; } SLPoint;
typedef struct { SLPoint position, velocity; } SLVector;

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;
    int32_t state;        // 4 = touching down, 5 = touching
    int32_t fingerID;
    int32_t handID;
    SLVector normalized;  // 0...1, origin at the bottom left
    float size;
    int32_t reserved1;
    float angle;
    float majorAxis;
    float minorAxis;
    SLVector absolute;
    int32_t reserved2;
    int32_t reserved3;
    float density;
} SLTouch;

typedef int (*SLContactCallback)(void *device, SLTouch *touches, int count, double timestamp, int frame);

bool SLMultitouchAvailable(void);
/// Starts every connected trackpad (Magic Mouse excluded). Returns how many started.
int SLMultitouchStart(SLContactCallback callback);
void SLMultitouchStop(void);

/// Clicks the haptic motor of one trackpad, or of all of them when device is
/// NULL. Returns false when no motor answered. Safe to call from any thread.
bool SLHapticTick(void *device, bool strong);

bool SLBrightnessAvailable(CGDirectDisplayID display);
bool SLBrightnessGet(CGDirectDisplayID display, float *value);
bool SLBrightnessSet(CGDirectDisplayID display, float value);

/// External monitors that answer DDC/CI. Values are 0...1. Refresh reads their
/// current brightness and returns false when none answered. Set writes an
/// absolute value, Shift adds a change. All return false when nothing was written.
bool SLExternalBrightnessRefresh(float *value);
bool SLExternalBrightnessSet(float value);
bool SLExternalBrightnessShift(float delta);
/// Forgets the monitors found so far. They are looked for again on the next call.
void SLExternalBrightnessInvalidate(void);

#endif
