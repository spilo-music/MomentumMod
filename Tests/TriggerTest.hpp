#pragma once
#include "../Source/World/World.hpp"
#include <cassert>
#include <cstdio>

void TestPortals(const World &world)
{
    const auto &logic = world.logic;
    assert(logic.zones.size() == 88);
    int portals = 0, landmarks = 0;
    for (const Trigger &z : logic.zones)
    {
        if (z.kind != "teleport") continue;
        ++portals;
        Session run;
        auto &solid = z.volume.solids.front();
        Vec center = (solid.minimum+solid.maximum)*.5f;
        Player player{center, Vec{123,0,-80}};
        float yaw = .75, pitch = -.2f;
        if (!z.filter.empty())
        {
            assert(!run.process(logic,player,center,yaw,pitch));
            run.name = logic.filters.at(z.filter);
        }
        bool fired = run.process(logic,player,center,yaw,pitch);
        if (!fired || run.lastTarget != z.target) printf("Portal %d -> %s\n",z.model,run.lastTarget.c_str());
        assert(fired && run.lastTarget == z.target);
        auto target = logic.targets.at(z.target);
        Vec expected = target.origin;
        if (!z.landmark.empty())
        {
            ++landmarks;
            expected += center - logic.targets.at(z.landmark).origin;
            assert(yaw == .75f && pitch == -.2f);
        }
        else assert(pitch == 0 && std::abs(yaw-target.yaw*float(M_PI/180)) < .001);
        assert(simd_distance(player.feet,expected) < .001);
        if (!z.stop) assert(player.velocity.x == 123 && player.velocity.z == -80);
        assert(!world.collision.sweep(player.feet,Vec{}).inside);
    }
    printf("%zu zones, %d teleports, %d landmarks\n",logic.zones.size(),portals,landmarks);
    assert(portals == 29 && landmarks == 6);

    Session fast;
    float yaw = 0, pitch = 0;
    Player player{Vec{1200,-2152,530}};
    assert(fast.process(logic,player,Vec{1350,-2152,530},yaw,pitch));
    assert(fast.lastTarget == "speed1unit_end");
}

void TestRoutes(const World &world)
{
    const auto &logic = world.logic;
    for (int y : {264,384,684,804,924})
    {
        Session run;
        Player p{Vec{-352,float(y),1260}};
        float yaw = float(M_PI), pitch = 0;
        for (int i = 0; i < 210 && !run.teleports; ++i)
            run.tick(logic,world.collision,p,Mode::Bhop,{Vec{-1,0,0}},yaw,pitch);
        printf("Door %d -> %s at %.1f %.1f %.1f\n",y,run.lastTarget.c_str(),p.feet.x,p.feet.y,p.feet.z);
        assert(run.teleports == 1 && !world.collision.sweep(p.feet,Vec{}).inside);
        run.tick(logic,world.collision,p,Mode::Bhop,{},yaw,pitch);
        if (y == 384) assert(run.armed && run.track == 2);
        if (y == 264) assert(run.armed && run.track == 1);
        if (y == 924) assert(run.notice.starts_with("Aux"));
    }
    Player p{Vec{6230,-3800,290}};
    float yaw = 0, pitch = 0;
    Session stress;
    for (int i = 0; i < 500; ++i)
        stress.tick(logic,world.collision,p,Mode::Bhop,{Vec{1,0,0}},yaw,pitch);
    printf("Stress: %d landmark loops at %.1f u/s\n",stress.teleports,p.speed());
    assert(stress.teleports >= 4 && p.speed() > 259);
}

void TestZones(const World &world)
{
    Session run;
    Player p{};
    float yaw = 0, pitch = 0;
    auto visit = [&](Vec feet)
    {
        p.feet = feet;
        return run.process(world.logic,p,feet,yaw,pitch);
    };
    auto zone = [&](int id)
    {
        for (const auto &z : world.logic.zones)
        {
            if (z.model != id) continue;
            const auto &s = z.volume.solids.front();
            return visit((s.minimum+s.maximum)*.5f);
        }
        throw std::runtime_error("Missing test zone");
    };
    zone(28);
    assert(run.armed && run.track == 2);
    p.velocity = Vec{400,0,0};
    visit(Vec{-352,608,1260});
    assert(run.running && p.speed() == 290);
    zone(29);
    run.now += .11;
    assert(zone(29) && run.lastTarget == "Checkpoint");
    assert(!world.collision.sweep(p.feet,Vec{}).inside);
    zone(28);
    zone(71);
    assert(run.stage == 2);
    assert(zone(34));
    assert(!world.collision.sweep(p.feet,Vec{}).inside);
    zone(71);
    zone(33);
    assert(run.finished && !run.running);
    zone(69);
    zone(14);
    visit(Vec{-352,608,1260});
    assert(zone(14));
    zone(15);
    assert(!zone(14));
    zone(20);
    run.now += .11;
    assert(zone(20));
    zone(41);
    assert(run.name == "player_tptest_lower");
    zone(42);
    assert(run.name == "player_tptest_upper");
    p.velocity = Vec{201,23,-120};
    zone(47);
    assert(p.velocity.x == 201 && p.velocity.z == 800);
    zone(62);
    assert(p.velocity.x < -1999 && p.velocity.z == 100);
    zone(43);
    assert(run.spawned.contains("spawner_pistol_weapon"));
    printf("Stages, onehop, multihop, filters, speed and outputs passed\n");
}

void TestZoneMovement(const World &world)
{
    Session run;
    float yaw = 0, pitch = 0;
    Player p{Vec{-520,112,1264.03125f},Vec{},true};
    for (int i = 0; i < 20; ++i)
        run.tick(world.logic,world.collision,p,Mode::Bhop,{Vec{1,0,0},true},yaw,pitch);
    assert(p.grounded && p.speed() == 0);
    run = Session{};
    p = Player{Vec{-384,112,1264.03125f},Vec{},true};
    for (int i = 0; i < 15; ++i)
        run.tick(world.logic,world.collision,p,Mode::Bhop,{Vec{},true},yaw,pitch);
    assert(p.grounded);
    run.tick(world.logic,world.collision,p,Mode::Bhop,{Vec{},true},yaw,pitch);
    assert(p.velocity.z > 250);

    int slides = 0;
    for (const Trigger &z : world.logic.zones)
    {
        if (!z.slide.active) continue;
        ++slides;
        const auto &s = z.volume.solids.front();
        Vec middle = (s.minimum+s.maximum)*.5f;
        p = Player{middle};
        run = Session{};
        run.tick(world.logic,Collision{},p,Mode::Bhop,{},yaw,pitch);
        assert(!run.touched.empty());
        assert(z.slide.noGravity ? p.velocity.z == 0 : p.velocity.z < 0);
    }
    assert(slides == 22);
    printf("Movement limits and %d slide zones passed\n",slides);
}
