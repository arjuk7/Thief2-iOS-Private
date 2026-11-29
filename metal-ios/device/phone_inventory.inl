#include "PhoneControls.h"
#include <doorphys.h>
#include <drkwbow.h>

static bool phoneProperty(ObjID object, const char *name)
{
   if (!object) return false;
   AutoAppIPtr(PropertyManager);
   cAutoIPtr<IProperty> prop(pPropertyManager->GetPropertyNamed(name));
   return prop && prop->IsRelevant(object);
}
int PhoneGetWeapon(void)
{
   if (IsBowEquipped()) return kPhoneBow;
   if (!pInventory || PlayerGetMode() != kPlayerModeSword) return kPhoneBlackjack;
   AutoAppIPtr(ObjectSystem);
   AutoAppIPtr(TraitManager);
   ObjID sword = pObjectSystem->GetObjectNamed("Sword");
   ObjID equipped = pInventory->Selection(kCurrentWeapon);
   return equipped && sword && pTraitManager->ObjHasDonor(equipped,sword) ? kPhoneSword : kPhoneBlackjack;
}
int PhoneGetPrompt(void)
{
   if (!pInventory) return kPhoneGeneric;
   ObjID world = frobWorldSelectObj;
   ObjID item = pInventory->Selection(kCurrentItem);
   if (!world) return kPhoneGeneric;
   if (IsToolFrob(item, world)) return phoneProperty(item, "PickSrc") ? kPhonePickLock : kPhoneUseItem;
   if (IsDoor(world)) return GetDoorStatus(world) == kDoorOpen ? kPhoneCloseDoor : kPhoneOpenDoor;
   sFrobActivate activation = {0, world, OBJ_NULL, kFrobLocWorld, kFrobLocNone, PlayerObject(), 0};
   if (FrobWouldPickup(&activation)) return kPhoneTakeObject;
   return phoneProperty(world, "Book") ? kPhoneReadBook : kPhoneGeneric;
}
void PhoneAttack(int phase)
{
   if (!pInventory) return;
   if (phase == 2) {
      abort_frob(kCurrentWeapon);
      if (IsBowEquipped()) AbortBowAttack();
   } else {
      if (!phase) set_expiration(kCurrentWeapon);
      use_weapon_command(phase != 0);
   }
}
// Pin the command and its targets for the whole contact. A missed world
// interaction can never fall through to consuming the equipped inventory item.
void PhoneUse(int phase, int itemOnly)
{
   if (!pInventory) return;
   if (phase == 2) { abort_frob(kCurrentItem); return; }
   if (phase == 1) {
      if (gItemStartTime == NO_START_TIME) return;
      if ((gItemStartFrob.src_loc == kFrobLocWorld && gItemStartFrob.src_obj != frobWorldSelectObj) ||
          (gItemStartFrob.dst_loc == kFrobLocWorld && gItemStartFrob.dst_obj != frobWorldSelectObj)) {
         abort_frob(kCurrentItem);
         return;
      }
      auto finish = gItemStartFrob;
      if (finish.src_loc == kFrobLocInv) set_expiration(kCurrentItem);
      finish.ms_down = GetSimTime() - gItemStartTime + 1;
      gItemStartTime = NO_START_TIME;
      FrobExecute(&finish);
      return;
   }
   if (gItemStartTime != NO_START_TIME) return;
   ObjID world = itemOnly ? OBJ_NULL : frobWorldSelectObj;
   ObjID item = pInventory->Selection(kCurrentItem);
   if ((itemOnly && !item) || (!itemOnly && !world)) return;
   if (!itemOnly && !IsToolFrob(item, world)) item = OBJ_NULL;
   gItemStartFrob = {};
   build_item_frob(item, world, &gItemStartFrob);
   gItemStartFrob.frobber = PlayerObject();
   gItemStartTime = GetSimTime();
   if (item) {
      gSelExpired[kCurrentItem] = NO_EXPIRATION;
#ifdef TOOL_HAND_ART
      if (world) pInventory->Wield(kCurrentItem);
#endif
   }
   FrobExecute(&gItemStartFrob);
}
void PhoneStow(void) { if (pInventory) clear_weapon_command(); }
void PhoneWheel(int ring, int phase, float x, float up)
{
   if (phase == 0) {
      if (InvUIRadialActive()) return;
      InvUIRadialSetMouse(FALSE);
      InvUIRadialSetActive(TRUE);
      if (InvUIRadialActive()) gPhoneWheelRing = ring;
   }
   if (!InvUIRadialActive() || gPhoneWheelRing != ring) return;
   if (phase == 1) InvUIRadialSetStick(ring, x, up);
   if (phase == 2 || phase == 3) {
      if (phase == 2) radial_apply(ring);
      gPhoneWheelRing = -1;
      radial_close(FALSE);
   }
}
int PhoneInventoryHit(float x, float y, int width, int height)
{
   if (!pInventory || width <= 0 || height <= 0) return -1;
   for (int i = 0; i < kNumItemSels; ++i) {
      auto &s = gRendState[i];
      if (!s.obj || !s.last_valid()) continue;
      const Rect &r = s.last;
      if (x * width >= r.ul.x && x * width < r.lr.x &&
          y * height >= r.ul.y && y * height < r.lr.y)
         return i == kCurrentWeapon ? kPhoneWeapon : kPhoneItem;
   }
   return -1;
}
