#pragma once
#ifdef __cplusplus
extern "C" {
#endif
void TDMPhoneEscape(int down);
int TDMMissionHasInput(void);
int TDMWaitingForPlayer(void);
void TDMReadyButton(int pressed);
void TDMWheelLabels(const char *const *labels, int count, int selected);
void TDMPhoneMantle(void);
void TDMRefreshControls(void);
#ifdef __cplusplus
}
#endif
