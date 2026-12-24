#pragma once
#include "Collision.hpp"

enum class Mode { Bhop, Surf };

struct SlideSettings
{
    bool active = false;
    bool allowJump = false;
    bool stick = false;
    bool noGravity = false;
};

struct Controls
{
    Vec wish{};
    bool jump = false;
    bool duck = false;
    bool walk = false;
    SlideSettings slide;
    float yaw = 0, pitch = 0;
};

enum class Immersion { Dry, Feet, Waist, Eyes };

struct Player
{
    Vec feet{};
    Vec velocity{};
    bool grounded = false;
    bool surfing = false;
    bool crouched = false;
    Immersion water = Immersion::Dry;
    Vec ladderNormal{}, exitPush{};
    float exitTime = 0, grabTime = 0;

    bool climbing() const { return simd_length_squared(ladderNormal) > .5f; }
    void sampleWater(const Collision &world);
    void detach();

    float height() const { return crouched ? 45 : 62; }
    Vec eye() const { return feet + Vec{0,0,crouched ? 47.f : 64.f}; }
    float speed() const { return simd_length(velocity.xy); }
    void tick(const Collision &world, Mode mode, Controls input);
    static double interval(Mode mode) { return mode == Mode::Bhop ? .010 : .015; }
};
