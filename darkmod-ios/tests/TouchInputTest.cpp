#include "TouchInput.h"
#include <cassert>

int main() {
    TDMSetMove(.5f,-.75f);
    TDMAddLook(4,5);
    TDMAddLook(-3,8);
    TDMSetButton(11,true);
    TDMSetButton(11,false);
    TDMSetButton(12,true);
    auto a=TDMReadTouchFrame();
    assert(a.side==.5f && a.forward==-.75f && a.dx==1 && a.dy==13);
    assert(a.pressed==11 && TDMButtonHeld(11));
    auto b=TDMReadTouchFrame();
    assert(b.pressed==-1 && !TDMButtonHeld(11) && b.dx==0 && b.dy==0);
    assert(TDMReadTouchFrame().pressed==12 && TDMButtonHeld(12));
    TDMResetTouchInput();
    auto empty=TDMReadTouchFrame();
    assert(empty.side==0 && empty.forward==0 && empty.pressed==-1 && !TDMButtonHeld(12));
}
