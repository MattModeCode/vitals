#include "smc.h"
#include <IOKit/IOKitLib.h>
#include <libkern/OSByteOrder.h>
#include <math.h>
#include <string.h>

// Layout of AppleSMC's undocumented user client struct. The kernel rejects any other size.
typedef struct {
    uint32_t key;
    struct { uint8_t major, minor, build, reserved; uint16_t release; } version;
    struct { uint16_t version, length; uint32_t cpu, gpu, memory; } limits;
    struct { uint32_t size, type; uint8_t attributes; } info;
    uint8_t result, status, command;
    uint32_t index;
    uint8_t bytes[32];
} Request;
_Static_assert(sizeof(Request) == 80, "AppleSMC expects 80 bytes");

enum { READ_VALUE = 5, READ_KEY_AT_INDEX = 8, READ_INFO = 9 };

static int call(Request *request, Request *reply) {
    static io_connect_t connection;
    if (!connection) {
        io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
        if (!service) return 0;
        kern_return_t opened = IOServiceOpen(service, mach_task_self(), 0, &connection);
        IOObjectRelease(service);
        if (opened != KERN_SUCCESS) { connection = 0; return 0; }
    }
    size_t size = sizeof(Request);
    return IOConnectCallStructMethod(connection, 2, request, size, reply, &size) == KERN_SUCCESS && reply->result == 0;
}

static int read_value(uint32_t key, Request *reply, uint32_t *type) {
    Request request = { .key = key, .command = READ_INFO }, info = {0};
    if (!call(&request, &info)) return 0;
    *type = info.info.type;
    request.info = info.info;
    request.command = READ_VALUE;
    return call(&request, reply);
}

uint32_t smc_key_count(void) {
    Request reply = {0};
    uint32_t type, count;
    if (!read_value('#KEY', &reply, &type)) return 0;
    memcpy(&count, reply.bytes, sizeof count);
    return OSSwapBigToHostInt32(count);
}

uint32_t smc_key_at(uint32_t index) {
    Request request = { .command = READ_KEY_AT_INDEX, .index = index }, reply = {0};
    return call(&request, &reply) ? reply.key : 0;
}

double smc_read(uint32_t key) {
    Request reply = {0};
    uint32_t type;
    if (!read_value(key, &reply, &type)) return NAN;
    if (type == 'ui8 ') return reply.bytes[0];
    if (type != 'flt ') return NAN;
    float value;
    memcpy(&value, reply.bytes, sizeof value);
    return value;
}
