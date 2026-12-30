#pragma once
#include <stdbool.h>

// The capture count is sampled in one-second windows. A 61 sample must
// not halve a 60 Hz stream. Distribute skips rather than rounding the
// divisor up, e.g. for 50 -> 30 or 60 -> 24. No buffering or sleeping.
static inline bool us_rate_take(unsigned *phase, unsigned input, unsigned limit) {
    if (!limit || input <= limit) {
        *phase = 0;
        return true;
    }
    *phase %= input;
    bool take = *phase < limit;
    *phase = (*phase + input - limit) % input;
    return take;
}
