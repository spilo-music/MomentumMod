#pragma once
#include "../Source/Gameplay/Practice.hpp"
#include "../Source/World/World.hpp"
#include <cassert>
#include <cstdio>

void TestPractice(const World &world)
{
    PracticePoint point;
    point.player = Player{Vec{-352,608,1260},Vec{121.0625f,24,52}};
    point.player.crouched = true;
    point.mode = Mode::Surf;
    point.name = "player_tptest_lower";
    point.yaw = 2.71f;
    point.pitch = -.23f;
    point.track = 2;
    point.stage = 1;
    point.running = true;
    point.elapsed = 3.125;
    PracticePoint copy;
    assert(copy.decode(point.encode(),world.collision,world.logic));
    assert(copy.encode() == point.encode());
    assert(!copy.decode("bad location",world.collision,world.logic));
    point.player.feet.z = 1242;
    assert(!copy.decode(point.encode(),world.collision,world.logic));

    Replay recording;
    assert(!recording.begin());
    for (int i = 0; i < 10000; ++i)
    {
        point.player.feet.x = i;
        recording.record(point.player,point.yaw,point.pitch,.01,i%1000==0);
    }
    assert(recording.begin() && recording.duration() > 89.98 && recording.duration() <= 90);
    assert(recording.current().eye.x >= 999);
    recording.seek(100);
    assert(recording.paused && recording.current().eye.x == 9999);
    recording.seek(-5);
    assert(std::abs(recording.current().eye.x-9499) <= 1);
    recording.seek(-200);
    assert(recording.position() == 0);
    recording.step(-1);
    assert(recording.tick()==1 && recording.paused);
    recording.step(1);
    assert(recording.tick()==2 && std::abs(recording.position()-.01)<.00001);
    recording.seek(100);
    recording.step(1);
    assert(recording.tick()==recording.length());
    recording.chapter(-1);
    assert(recording.current().eye.x==9000);
    recording.chapter(-1);
    assert(recording.current().eye.x==8000);
    recording.chapter(1);
    assert(recording.current().eye.x==9000);
    recording.goToTick(1);
    recording.goToTick(0);
    assert(recording.tick()==1);
    printf("Practice snapshots and replay boundaries passed\n");
}
