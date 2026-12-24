#pragma once
#include "Triggers.hpp"
#include <algorithm>
#include <cmath>
#include <deque>
#include <iomanip>
#include <sstream>

struct PracticePoint
{
    Player player;
    float yaw = 0, pitch = 0;
    Mode mode = Mode::Bhop;
    int track = 0, stage = 0, progress = -1;
    double elapsed = 0;
    bool running = false;
    std::string name;

    std::string encode() const
    {
        std::ostringstream s;
        s << std::setprecision(17);
        for (auto v : {player.feet,player.velocity,player.ladderNormal,player.exitPush})
            s << v.x << ' ' << v.y << ' ' << v.z << ' ';
        s << player.grounded << ' ' << player.surfing << ' ' << player.crouched << ' '
          << player.exitTime << ' ' << player.grabTime << ' ' << yaw << ' ' << pitch << ' '
          << int(mode) << ' ' << track << ' ' << stage << ' ' << progress << ' ' << elapsed
          << ' ' << running << ' ' << std::quoted(name);
        return s.str();
    }

    bool decode(const std::string &text, const Collision &world, const Logic &logic)
    {
        std::istringstream s(text);
        auto read = [&](Vec &v)
        {
            float x,y,z;
            if (!(s >> x >> y >> z)) return false;
            v = Vec{x,y,z};
            return simd_length(v) < 200000;
        };
        if (!read(player.feet) || !read(player.velocity) || !read(player.ladderNormal) || !read(player.exitPush))
            return false;
        int profile;
        if (!(s >> player.grounded >> player.surfing >> player.crouched >> player.exitTime
                >> player.grabTime >> yaw >> pitch >> profile >> track >> stage >> progress
                >> elapsed >> running >> std::quoted(name))) return false;
        if (profile < 0 || profile > 1 || progress < -1 || progress >= int(logic.zones.size())
            || std::abs(pitch) > 1.57f || world.sweep(player.feet,Vec{},player.height()).inside)
            return false;
        mode = Mode(profile);
        player.sampleWater(world);
        return true;
    }
};

struct Frame
{
    Vec eye;
    float yaw, pitch, speed;
    double time;
    bool chapter;
};

class Replay
{
    std::deque<Frame> frames;
    double clock = 0;
    size_t index = 0;

public:
    bool active = false, paused = false;

    void record(const Player &player, float yaw, float pitch, double dt, bool chapter=false)
    {
        clock += dt;
        frames.push_back({player.eye(),yaw,pitch,player.speed(),clock,chapter});
        while (frames.front().time < clock-90) frames.pop_front();
    }

    bool begin()
    {
        if (frames.size() < 2) return false;
        index = 0;
        active = true;
        paused = false;
        cursor = frames.front().time;
        return true;
    }

    void seek(double delta)
    {
        if (!active) return;
        cursor = std::clamp(cursor+delta,frames.front().time,frames.back().time);
        while (index+1 < frames.size() && frames[index+1].time <= cursor) ++index;
        while (index && frames[index].time > cursor) --index;
        if (cursor >= frames.back().time) paused = true;
    }

    void step(int direction)
    {
        if (!active) return;
        paused = true;
        if (direction > 0 && index+1 < frames.size()) ++index;
        if (direction < 0 && index) --index;
        cursor = frames[index].time;
    }

    void goToTick(size_t tick)
    {
        if (!active || tick<1 || tick>frames.size()) return;
        paused = true;
        index = tick-1;
        cursor = frames[index].time;
    }

    void chapter(int direction)
    {
        if (!active) return;
        size_t target = index;
        do
        {
            if (direction<0 && target) --target;
            else if (direction>0 && target+1<frames.size()) ++target;
            else break;
        }
        while (!frames[target].chapter);
        goToTick(target+1);
    }

    size_t tick() const { return index+1; }
    size_t length() const { return frames.size(); }
    const Frame &current() const { return frames.at(index); }
    double position() const { return cursor-frames.front().time; }
    double duration() const { return frames.back().time-frames.front().time; }

private:
    double cursor = 0;
};
