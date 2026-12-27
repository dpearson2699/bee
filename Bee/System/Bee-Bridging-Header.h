// Private IOBluetooth functions that switch the Bluetooth radio, the same ones Bluesnooze and blueutil use.
// 1 is on, 0 is off.
int IOBluetoothPreferenceGetControllerPowerState(void);
void IOBluetoothPreferenceSetControllerPowerState(int state);

#include <CoreGraphics/CGDirectDisplay.h>

extern int DisplayServicesGetBrightness(CGDirectDisplayID display, float *level) __attribute__((weak_import));
extern int DisplayServicesSetBrightness(CGDirectDisplayID display, float level) __attribute__((weak_import));

static inline bool BeeCanControlBacklight(void) {
    return DisplayServicesGetBrightness != NULL && DisplayServicesSetBrightness != NULL;
}
