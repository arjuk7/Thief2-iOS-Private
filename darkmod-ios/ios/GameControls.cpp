#include "precompiled.h"
#include "framework/KeyInput.h"
#include "framework/Session.h"
#include "sys/posix/posix_public.h"
#include "game/FrobDoor.h"
#include "game/Inventory/Category.h"
#include "game/Inventory/Inventory.h"
#include "game/Inventory/WeaponItem.h"
#include "PhoneControls.h"
#include "PhoneRuntime.h"
#include "TouchInput.h"
#include <string>
#include <vector>

namespace {
struct Choice { int slot; std::string name, label; };
std::vector<Choice> choices;
int selected=-1;
bool leanActive[2]{};

void displayWheel() {
    std::vector<const char *> labels;
    for (const auto &choice : choices) labels.push_back(choice.label.c_str());
    TDMWheelLabels(labels.data(), int(labels.size()), selected);
}
}

int TDMWaitingForPlayer() {
    auto *player = gameLocal.GetLocalPlayer();
    return player && !gameLocal.framenum && !player->IsReady()
        && session && !session->GetGui(idSession::gtActive);
}
void TDMReadyButton(int pressed) { TDMSetButton(UB_ATTACK, pressed); }
int TDMMissionHasInput() {
    return session && !session->GetGui(idSession::gtActive) && gameLocal.GetLocalPlayer() && !TDMWaitingForPlayer();
}
void TDMPhoneEscape(int down) {
    Posix_QueEvent(SE_KEY, K_ESCAPE, down, 0, nullptr);
}
void PhoneMove(float side,float forward,int) { TDMSetMove(side,forward); }
int PhoneIsCrouched() {
    auto *p=gameLocal.GetLocalPlayer();
    return p && (p->m_CrouchIntent || p->GetPlayerPhysics()->IsCrouching());
}
void PhoneStance(int crouch) {
    // An absolute stance gesture has the same meaning with either keyboard toggle preference.
    if (auto *p=gameLocal.GetLocalPlayer()) p->m_CrouchIntent=bool(crouch);
}
void PhoneLean(int side,int down) {
    if (side) {
        int which=side<0?0:1;
        if (leanActive[which]==bool(down)) return;
        leanActive[which]=bool(down);
        TDMSetButton(which==0 ? UB_LEAN_LEFT : UB_LEAN_RIGHT, down);
    }
}
void PhoneJump(int down) { TDMSetButton(UB_UP,down); }
void TDMPhoneMantle() { TDMSetButton(UB_MANTLE,true); TDMSetButton(UB_MANTLE,false); }
void PhoneAttack(int phase) {
    if (phase==2) {
        // TDM's parry command cancels a drawn bow.
        TDMSetButton(UB_PARRY_MANIPULATE,true);
        TDMSetButton(UB_ATTACK,false);
        TDMSetButton(UB_PARRY_MANIPULATE,false);
    } else TDMSetButton(UB_ATTACK,phase==0);
}
void PhoneUse(int phase,int itemOnly) {
    TDMSetButton(itemOnly?UB_INVENTORY_USE:UB_FROB,phase==0);
}
int PhoneGetPrompt() {
    auto *p=gameLocal.GetLocalPlayer();
    auto *ent=p?p->m_FrobEntity.GetEntity():nullptr;
    if (!ent) return kPhoneGeneric;
    if (ent->IsType(CFrobDoor::Type)) {
        auto *door=static_cast<CFrobDoor *>(ent);
        if (door->IsLocked()) return kPhonePickLock;
        return door->IsOpen()?kPhoneCloseDoor:kPhoneOpenDoor;
    }
    if (ent->spawnArgs.GetString("xdata_contents")[0]) return kPhoneReadBook;
    if (ent->spawnArgs.GetString("inv_name")[0]) return kPhoneTakeObject;
    return kPhoneGeneric;
}
int PhoneGetWeapon() {
    auto *p=gameLocal.GetLocalPlayer();
    if (p) {
        auto w=p->GetCurrentWeaponItem();
        if (w && w->GetProjectileDefName().Length()) return kPhoneBow;
        if (w && w->GetWeaponName().Find("sword")>=0) return kPhoneSword;
    }
    return kPhoneBlackjack;
}
void PhoneStow() { if (auto *p=gameLocal.GetLocalPlayer()) p->SelectWeapon(0,false); }
void PhoneWheel(int ring,int phase,float x,float up) {
    auto *p=gameLocal.GetLocalPlayer();
    if (phase==0 && p) {
        choices.clear(); selected=-1;
        auto inv=p->Inventory();
        for (int g=0;g<inv->GetNumCategories();++g) {
            auto group=inv->GetCategory(g);
            for (int n=0;n<group->GetNumItems();++n) {
                auto item=group->GetItem(n);
                if (!item) continue;
                auto weapon=std::dynamic_pointer_cast<CInventoryWeaponItem>(item);
                if (ring==0 ? (!weapon || !weapon->HasAmmo()) : item->GetType()!=CInventoryItem::IT_ITEM) continue;
                const char *name=item->GetName().c_str();
                choices.push_back({weapon?weapon->GetWeaponIndex():-1,name,common->Translate(name)});
            }
        }
        displayWheel();
    } else if (phase==1 && !choices.empty()) {
        double angle=atan2(x,up);
        if (angle<0) angle+=2*idMath::PI;
        int next=int(floor(angle*choices.size()/(2*idMath::PI)+0.5))%int(choices.size());
        if (next!=selected) { selected=next; displayWheel(); }
    } else if (phase>=2) {
        if (phase==2 && p && selected>=0 && selected<int(choices.size())) {
            const auto &c=choices[selected];
            if (ring==0) p->SelectWeapon(c.slot,false);
            else p->SelectInventoryItem(c.name.c_str());
        }
        choices.clear(); selected=-1; TDMWheelLabels(nullptr,0,-1);
    }
}
