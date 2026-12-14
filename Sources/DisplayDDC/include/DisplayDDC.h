#pragma once
#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>
#include <stdint.h>

CF_ASSUME_NONNULL_BEGIN

enum { DDCBrightness = 0x10, DDCVolume = 0x62 };

CF_RETURNS_RETAINED CFTypeRef _Nullable DDCServiceCreate(uint32_t vendor, uint32_t product, uint32_t serial);
bool DDCRead(CFTypeRef service, uint8_t code, uint16_t *current, uint16_t *maximum);
bool DDCWrite(CFTypeRef service, uint8_t code, uint16_t value);

CF_ASSUME_NONNULL_END
