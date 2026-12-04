#pragma once
#ifdef __cplusplus
extern "C" {
#endif
enum PhoneControl { kPhoneMove, kPhoneLook, kPhoneAttack, kPhoneInteract, kPhoneWeapon, kPhoneItem, kPhoneStance, kPhoneLeanLeft, kPhoneLeanRight, kPhonePause, kPhoneCancelBow, kPhoneControlCount };
enum PhonePrompt { kPhoneGeneric, kPhoneOpenDoor, kPhoneTakeObject, kPhoneReadBook, kPhonePickLock, kPhoneUseItem, kPhoneCloseDoor };
enum PhoneWeaponKind { kPhoneBlackjack, kPhoneBow, kPhoneSword };
void PhoneMove(float x, float forward, int creep);
void PhoneLean(int side, int down);
void PhoneJump(int down);
void PhoneStance(int crouch);
int PhoneIsCrouched(void);
void PhoneAttack(int phase); /* 0 begin, 1 finish, 2 abort */
void PhoneUse(int phase, int itemOnly);
int PhoneGetPrompt(void);
int PhoneGetWeapon(void);
void PhoneStow(void);
void PhoneWheel(int ring, int phase, float x, float up);
int PhoneInventoryHit(float x, float y, int width, int height);
int PhoneHit(float x, float y);
void PhoneSize(float *width, float *height);
void PhoneDisplay(int weapon, int prompt, int drawing, int lean, int ring);
#ifdef __cplusplus
}
#endif
