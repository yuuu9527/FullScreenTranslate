#pragma once
#include <math.h>
#include <stdbool.h>

static inline double yu_fullscreentranslate_lensZoom(double start, double factor) {
    if (!isfinite(start)) start = 2.5;
    if (!isfinite(factor) || factor <= 0) factor = 1;
    return fmax(1, fmin(6, start * factor));
}
static inline bool yu_fullscreentranslate_outsideLens(double x, double y, double diameter) {
    return isfinite(x) && isfinite(y) && diameter > 0 && hypot(x,y) > diameter * .5;
}
