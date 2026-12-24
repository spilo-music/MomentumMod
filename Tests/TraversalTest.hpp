#pragma once
#include "../Source/World/World.hpp"
#include <cassert>
#include <cmath>
#include <cstdio>

void TestWater(const World &world, Mode mode)
{
    const auto &c = world.collision;
    assert(c.water.size() == 4);
    Player p{Vec{2280,-1300,32.03125f}};
    p.sampleWater(c);
    assert(p.water == Immersion::Feet);
    p.feet.x = 2504;
    p.sampleWater(c);
    assert(p.water == Immersion::Waist);
    p.feet.x = 2730;
    p.sampleWater(c);
    assert(p.water == Immersion::Waist);
    p.crouched = true;
    p.sampleWater(c);
    assert(p.water == Immersion::Eyes);

    p = Player{Vec{3300,-1980,100}};
    for (int i = 0; i < 100; ++i) p.tick(c,mode,{});
    assert(p.water == Immersion::Eyes && p.velocity.z < 0 && !p.grounded);
    p = Player{Vec{3300,-1980,-100}};
    for (int i = 0; i < 80; ++i) p.tick(c,mode,{Vec{0,1,0}});
    assert(p.water == Immersion::Eyes && std::abs(p.speed()-208) < .01f);
    p = Player{Vec{3300,-1980,-100}};
    for (int i = 0; i < 100 && p.water != Immersion::Feet; ++i)
        p.tick(c,mode,{Vec{},true});
    assert(p.water == Immersion::Feet && p.velocity.z > 0);
    p = Player{Vec{3300,-1980,-100}};
    Controls dive{Vec{1,0,0}};
    dive.pitch = -.8f;
    for (int i = 0; i < 32; ++i) p.tick(c,mode,dive);
    assert(p.velocity.z < -80 && p.feet.z < -115);
    p = Player{Vec{3000,-1980,-15}};
    Controls leave{Vec{-1,0,0}};
    leave.yaw = float(M_PI);
    bool jumped = false;
    for (int i = 0; i < 160; ++i)
    {
        p.tick(c,mode,leave);
        jumped |= p.exitTime > 0;
        assert(!c.sweep(p.feet,Vec{}).inside);
    }
    assert(jumped && p.water == Immersion::Dry && p.feet.x < 2872 && p.feet.z >= 32);
    Session run;
    p = Player{Vec{2730,-900,48}};
    float yaw = float(M_PI_2), pitch = 0;
    for (int i = 0; i < 130 && !run.teleports; ++i)
        run.tick(world.logic,c,p,mode,{Vec{0,1,0}},yaw,pitch);
    assert(run.lastTarget == "watertest_tp" && p.water == Immersion::Waist);
    assert(p.velocity.y > 200 && p.feet.y < -1750);
}

void TestLadder(const Collision &world, Mode mode, Vec start, Vec direction, float top)
{
    Player p{start};
    Controls move{direction};
    move.yaw = atan2f(direction.y,direction.x);
    for (int i = 0; i < 120 && !p.climbing(); ++i) p.tick(world,mode,move);
    assert(p.climbing() && std::abs(p.velocity.z-200) < .01f);
    Player parked = p;
    parked.tick(world,mode,{});
    assert(parked.climbing() && simd_length(parked.velocity) == 0);
    Controls crouch = move;
    crouch.duck = true;
    parked.tick(world,mode,crouch);
    assert(parked.crouched && std::abs(parked.velocity.z-68) < .01f);
    Controls reverse = move;
    reverse.wish = -direction;
    parked.tick(world,mode,reverse);
    assert(parked.velocity.z < -190);
    for (int i = 0; i < 14; ++i) p.tick(world,mode,move);
    Player pushed = p;
    pushed.tick(world,mode,{Vec{},true});
    assert(!pushed.climbing() && simd_dot(pushed.velocity,direction) < -269);
    Controls down = move;
    down.pitch = -1.2f;
    parked = p;
    parked.tick(world,mode,down);
    assert(parked.velocity.z < 0);
    for (int i = 0; i < 350 && (!p.grounded || p.feet.z < top); ++i)
    {
        p.tick(world,mode,move);
        assert(!world.sweep(p.feet,Vec{}).inside);
    }
    assert(!p.climbing() && p.grounded && p.feet.z >= top);
    p.feet += direction * 34.f;
    p.velocity = Vec{};
    for (int i = 0; i < 90 && !p.climbing(); ++i) p.tick(world,mode,reverse);
    assert(p.climbing());
    p.tick(world,mode,reverse);
    assert(p.velocity.z < -190);
}

void TestTraversal(const World &world)
{
    for (auto mode : {Mode::Bhop,Mode::Surf})
    {
        TestWater(world,mode);
        TestLadder(world.collision,mode,Vec{-880,-3176,-185},Vec{-1,0,0},288);
        TestLadder(world.collision,mode,Vec{1592,-3880,-78},Vec{0,1,0},32);
        printf("Water and both ladders passed at %.0f ms\n",Player::interval(mode)*1000);
    }
}
