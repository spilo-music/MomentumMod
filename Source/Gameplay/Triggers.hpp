#pragma once
#include "../Physics/Movement.hpp"
#include <string>
#include <unordered_map>
#include <unordered_set>

struct Target
{
    Vec origin{};
    float yaw = 0;
};

struct Trigger
{
    Collision volume;
    std::string kind, target, landmark, filter, assign, message, spawn, remove;
    Target anchor;
    int model = 0, track = -1, flags = 0, zone = 0;
    float hold = 0, limit = 0, delay = 0;
    Vec speed{};
    bool keepHorizontal = false, keepVertical = false, startOnJump = false;
    bool resetAngles = true, stop = false;
    SlideSettings slide;
};

struct Logic
{
    std::vector<Trigger> zones;
    std::unordered_map<std::string, Target> targets;
    std::unordered_map<std::string, std::string> filters, messages, templates;
};

struct Session
{
    int track = 0, stage = 0, teleports = 0, groundTicks = 0;
    bool running = false, finished = false, armed = false;
    double elapsed = 0, now = 0, noticeUntil = 0;
    int progress = -1;
    std::string name, notice, lastTarget;
    std::unordered_set<int> used;
    std::unordered_map<int,double> touched;
    std::unordered_map<std::string,double> spawned;

    void tick(const Logic &logic, const Collision &world, Player &player, Mode mode,
              Controls input, float &yaw, float &pitch);
    bool process(const Logic &logic, Player &player, Vec from, float &yaw, float &pitch);
    std::string status() const;

private:
    void display(std::string text, double duration = 1.5);
    void leave(const Trigger &zone, Player &player);
    void checkpoint(int index);
    void enter(const Logic &logic, int index, Player &player);
    void start();
};
