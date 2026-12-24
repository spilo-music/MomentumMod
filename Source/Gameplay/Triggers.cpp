#include "Triggers.hpp"
#include <algorithm>
#include <cmath>
#include <cstdio>

namespace
{
void LimitSpeed(Player &player, float limit)
{
    float speed = player.speed();
    if (speed > limit)
    {
        player.velocity.x *= limit/speed;
        player.velocity.y *= limit/speed;
    }
}

bool Matches(const Logic &logic, const Session &session, const Trigger &zone)
{
    if (zone.track >= 0 && zone.kind != "timer_start" && session.track != zone.track)
        return false;
    if (zone.filter.empty()) return true;
    auto match = logic.filters.find(zone.filter);
    return match != logic.filters.end() && match->second == session.name;
}

void Restrict(Controls &input, int flags, float yaw, int groundTicks)
{
    Vec ahead{cosf(yaw),sinf(yaw),0}, right{ahead.y,-ahead.x,0};
    float x = simd_dot(input.wish,ahead), y = simd_dot(input.wish,right);
    if ((x > 0 && (flags & (1<<13))) || (x < 0 && (flags & (1<<16)))) x = 0;
    if ((y < 0 && (flags & (1<<14))) || (y > 0 && (flags & (1<<15)))) y = 0;
    input.wish = ahead*x + right*y;
    if (flags & (1<<17)) input.jump = false;
    if (flags & (1<<18)) input.duck = false;
    if ((flags & (1<<19)) && groundTicks < 15) input.jump = false;
    if (flags & (1<<20)) input.walk = false;
}
}

void Session::display(std::string text, double duration)
{
    notice = std::move(text);
    noticeUntil = now + duration;
}

void Session::checkpoint(int index)
{
    progress = index;
    used.clear();
}

void Session::start()
{
    if (!armed) return;
    armed = false;
    running = true;
    elapsed = 0;
}

void Session::leave(const Trigger &z, Player &player)
{
    if (z.kind == "timer_start" && z.track == track)
    {
        start();
        if (z.flags & (1<<13)) LimitSpeed(player,z.limit);
    }
}

void Session::enter(const Logic &logic, int index, Player &player)
{
    const auto &z = logic.zones[index];
    if (z.kind == "multiple")
    {
        if (!z.assign.empty()) name = z.assign;
        if (logic.messages.contains(z.message)) display(logic.messages.at(z.message),6);
        if (logic.templates.contains(z.spawn))
        {
            auto weapon = logic.templates.at(z.spawn);
            spawned[weapon] = weapon == z.remove ? now + z.delay : INFINITY;
            display(weapon.find("pistol") != std::string::npos ? "Pistol" : "Grenade");
        }
    }
    else if (z.kind == "setspeed")
    {
        if (!z.keepHorizontal)
        {
            player.velocity.x = z.speed.x;
            player.velocity.y = z.speed.y;
        }
        if (!z.keepVertical) player.velocity.z = z.speed.z;
        if (player.velocity.z > 0) player.grounded = false;
        display("Speed boost");
    }
    else if (z.kind == "timer_start")
    {
        if (!running) LimitSpeed(player,260);
        track = z.track;
        stage = 1;
        armed = true;
        running = finished = false;
        elapsed = 0;
        checkpoint(index);
    }
    else if (z.kind == "timer_stage")
    {
        stage = z.zone;
        checkpoint(index);
    }
    else if (z.kind == "timer_stop" && running)
    {
        finished = true;
        running = false;
    }
    else if (z.kind == "progress")
    {
        checkpoint(index);
        display("Checkpoint");
    }
    else if (z.kind == "resetonehop")
    {
        used.clear();
        display("Onehop reset");
    }
}

bool Session::process(const Logic &logic, Player &player, Vec from, float &yaw, float &pitch)
{
    std::vector<std::pair<float,int>> hits;
    Vec delta = player.feet-from;
    for (int i = 0; i < int(logic.zones.size()); ++i)
    {
        const auto &z = logic.zones[i];
        Hit hit = z.volume.sweep(from,delta,player.height());
        if (hit.fraction < 1) hits.emplace_back(hit.fraction,i);
        else if (touched.erase(i)) leave(z,player);
    }
    std::sort(hits.begin(), hits.end());
    for (auto [fraction,i] : hits)
    {
        const auto &z = logic.zones[i];
        if (!Matches(logic,*this,z))
        {
            touched.erase(i);
            continue;
        }
        auto [seen,first] = touched.try_emplace(i,now);
        if (first) enter(logic,i,player);
        bool repeated = z.kind == "onehop" && first && !used.insert(i).second;
        bool expired = (z.kind == "onehop" || z.kind == "multihop") && now-seen->second+1e-7 >= z.hold;
        bool fallback = z.kind == "teleport_progress" || repeated || expired;
        bool portal = z.kind == "teleport" && logic.targets.contains(z.target);
        if (portal || (fallback && progress >= 0))
        {
            Target destination = portal ? logic.targets.at(z.target) : logic.zones[progress].anchor;
            for (auto [active,time] : touched) leave(logic.zones[active],player);
            touched.clear();
            if (!z.landmark.empty() && logic.targets.contains(z.landmark))
                player.feet += destination.origin - logic.targets.at(z.landmark).origin;
            else
            {
                player.feet = destination.origin;
                if (z.resetAngles)
                {
                    yaw = destination.yaw * float(M_PI/180);
                    pitch = 0;
                }
            }
            if (z.stop) player.velocity = Vec{};
            player.detach();
            player.grounded = player.surfing = false;
            groundTicks = 0;
            ++teleports;
            lastTarget = portal ? z.target : "Checkpoint";
            if (noticeUntil <= now || notice.size() < 24) display(lastTarget,.9);
            return true;
        }
        if (!z.volume.sweep(player.feet,Vec{},player.height()).inside)
        {
            touched.erase(i);
            leave(z,player);
        }
    }
    return false;
}

void Session::tick(const Logic &logic, const Collision &world, Player &player, Mode mode,
                   Controls input, float &yaw, float &pitch)
{
    double dt = Player::interval(mode);
    if (process(logic,player,player.feet,yaw,pitch))
    {
        player.sampleWater(world);
        now += dt;
        if (running) elapsed += dt;
        return;
    }
    const Trigger *slide = nullptr;
    double latest = -1;
    bool jumpStart = false;
    for (int i = 0; i < int(logic.zones.size()); ++i)
    {
        if (!touched.contains(i)) continue;
        const auto &z = logic.zones[i];
        if (z.kind == "limitmovement") Restrict(input,z.flags,yaw,groundTicks);
        if (z.kind == "slide" && touched.at(i) >= latest)
        {
            latest = touched.at(i);
            slide = &z;
        }
        if (z.kind == "timer_start") jumpStart = z.startOnJump;
        if (z.kind == "userinput" && input.jump) display("Jump",.3);
    }
    if (slide) input.slide = slide->slide;
    if (jumpStart && input.jump && player.grounded) start();
    Vec before = player.feet;
    input.yaw = yaw;
    input.pitch = pitch;
    player.tick(world,mode,input);
    if (slide && input.slide.stick)
    {
        Vec down{0,0,-8192};
        Hit ground = world.sweep(player.feet,down,player.height());
        Vec foot = player.feet + down*ground.fraction;
        if (!ground.inside && ground.normal.z > 0 && slide->volume.sweep(foot,Vec{},player.height()).inside)
        {
            player.feet = foot;
            player.velocity -= ground.normal * simd_dot(ground.normal,player.velocity);
        }
    }
    groundTicks = player.grounded ? std::min(groundTicks+1,15) : 0;
    now += dt;
    if (running) elapsed += dt;
    std::erase_if(spawned,[&](const auto &item){ return item.second <= now; });
    if (process(logic,player,before,yaw,pitch)) player.sampleWater(world);
}

std::string Session::status() const
{
    if (armed || running || finished)
    {
        char label[128];
        snprintf(label,sizeof(label),"Track %d   /   Stage %d   /   %s %.3f",track,stage,
                 finished ? "Finish" : armed ? "Ready" : "Time",elapsed);
        return label;
    }
    return now < noticeUntil ? notice : "";
}
