#pragma once
#include "Movement.hpp"

namespace Traversal
{
bool Climb(Player &player, const Collision &world, const Controls &input, float dt);
bool Swim(Player &player, const Collision &world, const Controls &input, float dt);
void CatchLadder(Player &player, const Collision &world);
}
