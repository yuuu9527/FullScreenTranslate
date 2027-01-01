#include "YuFullScreenTranslateLensMotion.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    assert(yu_fullscreentranslate_lensZoom(2.5, 2) == 5);
    assert(yu_fullscreentranslate_lensZoom(5, 0.4) == 2);
    assert(yu_fullscreentranslate_lensZoom(2.5,NAN)==2.5);
    assert(!yu_fullscreentranslate_outsideLens(95,0,190));
    assert(!yu_fullscreentranslate_outsideLens(57,76,190));
    assert(yu_fullscreentranslate_outsideLens(82,52,190));
    for (int i=-200;i<=200;++i) {
        double z=yu_fullscreentranslate_lensZoom(2.5,exp(i*.04));
        assert(isfinite(z) && z>=1 && z<=6);
        for(int j=-200;j<=200;++j)
            assert(yu_fullscreentranslate_outsideLens(i,j,190)==(i*i+j*j>9025));
    }
    puts("PASS: 160801 lens hit tests and zoom limits");
    return 0;
}
