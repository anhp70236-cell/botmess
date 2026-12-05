// esp.h
#pragma once
#include <string>
#include <vector>

#include "mwre/math.h"

namespace Esp {

struct Ent {
    Vec2 screen{0, 0};   // chan (vi tri world chieu xuong)
    Vec2 head{0, 0};     // dinh dau
    Vec2 feet{0, 0};
    float dist = 0;
    float hp = -1, maxHp = -1;
    std::string name;
    std::string team;
    bool bot = false;
    bool isSelf = false;
    bool dead = false;
    bool sameTeam = false;
};

void Start();
void Stop();
bool Running();
bool Ready();       // resolver + class da tim thay
bool InMatch();
bool InGame();      // alias cho menu
int ViewW();
int ViewH();
std::vector<Ent> Snapshot();

}  // namespace Esp
