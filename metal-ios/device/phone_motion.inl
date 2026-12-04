#include "PhoneControls.h"
void PhoneMove(float x, float forward, int creep)
{
   g_gamepadSidestepAxis = x;
   g_gamepadForwardAxis = forward;
   g_gamepadForceSneak = creep;
   UpdateGamepadMovement();
}
void PhoneLean(int side, int down)
{
   (side < 0 ? LeanLeftProc : LeanRightProc)(NULL, down ? "1" : "0", FALSE);
}
void PhoneJump(int down) { JumpProc(NULL, down ? "1" : "0", FALSE); }
int PhoneIsCrouched(void) { return GetPlayerMode() == kPM_Crouch; }
void PhoneStance(int crouch) { CrouchHoldProc(NULL, crouch ? "1" : "0", FALSE); }
