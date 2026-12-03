#include "TouchInput.h"
#include <array>
#include <deque>
#include <mutex>

namespace {
struct Edge { int action; bool down; };
std::mutex inputLock;
std::deque<Edge> edges;
std::array<bool, 256> desired{}, held{};
float sideMove{}, forwardMove{};
int lookX{}, lookY{};
}

void TDMSetMove(float side, float forward) {
    std::lock_guard<std::mutex> lock(inputLock);
    sideMove=side; forwardMove=forward;
}
void TDMAddLook(int x, int y) {
    std::lock_guard<std::mutex> lock(inputLock);
    lookX+=x; lookY+=y;
}
void TDMSetButton(int action, bool down) {
    std::lock_guard<std::mutex> lock(inputLock);
    if (action < 0 || action >= int(desired.size()) || desired[action] == down) return;
    desired[action]=down;
    edges.push_back({action,down});
}
void TDMResetTouchInput() {
    std::lock_guard<std::mutex> lock(inputLock);
    edges.clear(); desired.fill(false); held.fill(false);
    sideMove=forwardMove=0; lookX=lookY=0;
}
bool TDMButtonHeld(int action) {
    std::lock_guard<std::mutex> lock(inputLock);
    return action >= 0 && action < int(held.size()) && held[action];
}
TDMTouchFrame TDMReadTouchFrame() {
    std::lock_guard<std::mutex> lock(inputLock);
    TDMTouchFrame frame{sideMove,forwardMove,lookX,lookY,-1};
    lookX=lookY=0;
    // The game stores one impulse per tick. Preserve a rapid tap for at least one tick.
    if (!edges.empty()) {
        Edge e=edges.front(); edges.pop_front();
        held[e.action]=e.down;
        if (e.down) frame.pressed=e.action;
    }
    return frame;
}
