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
};

struct Player
{
    Vec feet{};
    Vec velocity{};
    bool grounded = false;
    bool surfing = false;
    bool crouched = false;

    float height() const { return crouched ? 45 : 62; }
    Vec eye() const { return feet + Vec{0,0,crouched ? 47.f : 64.f}; }
    float speed() const { return simd_length(velocity.xy); }
    void tick(const Collision &world, Mode mode, Controls input);
    static double interval(Mode mode) { return mode == Mode::Bhop ? .010 : .015; }
};
