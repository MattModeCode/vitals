#include <stdint.h>

/// Number of sensors the System Management Controller exposes, or 0 if it is unavailable.
uint32_t smc_key_count(void);

/// Four-character code of the sensor at `index`, or 0 on failure.
uint32_t smc_key_at(uint32_t index);

/// Current value of a sensor, or NaN if it is missing or not numeric.
double smc_read(uint32_t key);
