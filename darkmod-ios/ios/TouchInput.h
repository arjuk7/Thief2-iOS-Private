#pragma once

// UIKit and the game may run input and usercmd ticks on different threads.
void TDMSetMove(float side, float forward);
void TDMAddLook(int x, int y);
void TDMSetButton(int action, bool down);
void TDMResetTouchInput();
bool TDMButtonHeld(int action);
struct TDMTouchFrame {
    float side, forward;
    int dx, dy, pressed;
};
TDMTouchFrame TDMReadTouchFrame();
