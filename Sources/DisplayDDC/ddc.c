#include "DisplayDDC.h"
#include <IOKit/IOKitLib.h>
#include <string.h>
#include <unistd.h>

typedef CFTypeRef IOAVServiceRef;
extern IOAVServiceRef IOAVServiceCreateWithService(CFAllocatorRef allocator, io_service_t service);
extern IOReturn IOAVServiceReadI2C(IOAVServiceRef service, uint32_t chipAddress, uint32_t offset, void *outputBuffer, uint32_t outputBufferSize);
extern IOReturn IOAVServiceWriteI2C(IOAVServiceRef service, uint32_t chipAddress, uint32_t dataAddress, void *inputBuffer, uint32_t inputBufferSize);

enum { Chip = 0x37, Host = 0x51, DisplayAddress = 0x6E, ReplySeed = 0x50, WriteCycles = 2, WriteGapMicros = 10000, ReplyWaitMicros = 50000, CommandGapMicros = 50000, ReadAttempts = 3 };

static bool numberEquals(CFDictionaryRef dictionary, CFStringRef key, uint32_t expected) {
    CFTypeRef number = CFDictionaryGetValue(dictionary, key);
    int64_t value = -1;
    return number && CFGetTypeID(number) == CFNumberGetTypeID() && CFNumberGetValue(number, kCFNumberSInt64Type, &value) && (uint32_t)value == expected;
}

static bool attributesMatch(CFTypeRef attributes, uint32_t vendor, uint32_t product, uint32_t serial) {
    if (CFGetTypeID(attributes) != CFDictionaryGetTypeID()) return false;
    CFTypeRef nested = CFDictionaryGetValue(attributes, CFSTR("ProductAttributes"));
    CFDictionaryRef identity = nested && CFGetTypeID(nested) == CFDictionaryGetTypeID() ? nested : attributes;
    return numberEquals(identity, CFSTR("LegacyManufacturerID"), vendor) && numberEquals(identity, CFSTR("ProductID"), product) && numberEquals(identity, CFSTR("SerialNumber"), serial);
}

static bool framebufferName(uint32_t vendor, uint32_t product, uint32_t serial, io_name_t name) {
    io_iterator_t iterator;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOMobileFramebufferShim"), &iterator) != KERN_SUCCESS) return false;
    bool found = false;
    io_service_t shim;
    while ((shim = IOIteratorNext(iterator))) {
        CFTypeRef attributes = found ? NULL : IORegistryEntrySearchCFProperty(shim, kIOServicePlane, CFSTR("DisplayAttributes"), kCFAllocatorDefault, kIORegistryIterateRecursively);
        io_registry_entry_t framebuffer = 0;
        if (attributes && attributesMatch(attributes, vendor, product, serial) && IORegistryEntryGetParentEntry(shim, kIOServicePlane, &framebuffer) == KERN_SUCCESS) {
            found = IORegistryEntryGetName(framebuffer, name) == KERN_SUCCESS;
            IOObjectRelease(framebuffer);
        }
        if (attributes) CFRelease(attributes);
        IOObjectRelease(shim);
    }
    IOObjectRelease(iterator);
    return found;
}

static bool servesFramebuffer(io_service_t proxy, const char *framebuffer) {
    io_registry_entry_t endpoint = 0;
    io_name_t name = {0};
    if (IORegistryEntryGetParentEntry(proxy, kIOServicePlane, &endpoint) != KERN_SUCCESS) return false;
    bool named = IORegistryEntryGetName(endpoint, name) == KERN_SUCCESS;
    IOObjectRelease(endpoint);
    size_t length = strlen(framebuffer);
    return named && strncmp(name, framebuffer, length) == 0 && name[length] == ':';
}

CFTypeRef DDCServiceCreate(uint32_t vendor, uint32_t product, uint32_t serial) {
    io_name_t framebuffer = {0};
    if (!framebufferName(vendor, product, serial, framebuffer)) return NULL;
    io_iterator_t iterator;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) != KERN_SUCCESS) return NULL;
    io_service_t matched = 0, proxy;
    while ((proxy = IOIteratorNext(iterator))) {
        if (!matched && servesFramebuffer(proxy, framebuffer)) { matched = proxy; continue; }
        IOObjectRelease(proxy);
    }
    IOObjectRelease(iterator);
    if (!matched) return NULL;
    CFTypeRef service = IOAVServiceCreateWithService(kCFAllocatorDefault, matched);
    IOObjectRelease(matched);
    return service;
}

static uint8_t checksum(uint8_t seed, const uint8_t *bytes, int count) {
    for (int i = 0; i < count; i++) seed ^= bytes[i];
    return seed;
}

static bool send(CFTypeRef service, uint8_t *packet, uint32_t size) {
    packet[size - 1] = checksum(DisplayAddress ^ Host, packet, size - 1);
    bool sent = false;
    for (int cycle = 0; cycle < WriteCycles; cycle++) {
        usleep(WriteGapMicros);
        sent = IOAVServiceWriteI2C(service, Chip, Host, packet, size) == kIOReturnSuccess;
    }
    return sent;
}

static bool settle(bool result) {
    usleep(CommandGapMicros);
    return result;
}

bool DDCRead(CFTypeRef service, uint8_t code, uint16_t *current, uint16_t *maximum) {
    for (int attempt = 0; attempt < ReadAttempts; attempt++) {
        uint8_t request[4] = {0x82, 0x01, code, 0};
        uint8_t reply[11] = {0};
        if (!send(service, request, sizeof request)) continue;
        usleep(ReplyWaitMicros);
        if (IOAVServiceReadI2C(service, Chip, 0, reply, sizeof reply) != kIOReturnSuccess) continue;
        if (reply[2] != 0x02 || reply[3] != 0x00 || reply[4] != code || checksum(ReplySeed, reply, 10) != reply[10]) continue;
        *maximum = (uint16_t)(reply[6] << 8 | reply[7]);
        *current = (uint16_t)(reply[8] << 8 | reply[9]);
        return settle(true);
    }
    return settle(false);
}

bool DDCWrite(CFTypeRef service, uint8_t code, uint16_t value) {
    uint8_t packet[6] = {0x84, 0x03, code, (uint8_t)(value >> 8), (uint8_t)(value & 0xff), 0};
    return settle(send(service, packet, sizeof packet));
}
