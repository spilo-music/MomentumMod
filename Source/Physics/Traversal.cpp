#include "Traversal.hpp"
#include <algorithm>
#include <cmath>

namespace
{
constexpr Vec Up{0,0,1};

Vec Heading(float yaw)
{
    return {cosf(yaw),sinf(yaw),0};
}

Vec AimMotion(const Controls &input)
{
    Vec front = Heading(input.yaw);
    float forward = simd_dot(input.wish,front);
    return input.wish + (front * (cosf(input.pitch)-1) + Up * sinf(input.pitch)) * forward;
}

void CheckLedge(Player &p, const Collision &world, float yaw)
{
    Vec forward = Heading(yaw);
    if (p.velocity.z < -180 || simd_dot(p.velocity,forward) < 0) return;
    Vec reach = forward * 24.f;
    auto edge = world.sweep(p.feet + Up * (p.height()*.5f),reach,p.height());
    if (edge.inside || edge.fraction == 1) return;
    Vec above = p.eye() + Up*8.f;
    if (world.sweep(above,reach,p.height()).fraction < 1) return;
    Hit landing = world.sweep(above+reach,-Up*1024.f,p.height());
    if (landing.normal.z < .7f) return;
    p.exitPush = edge.normal * -50.f;
    p.velocity.z = 256;
    p.exitTime = 2;
}
}

void Player::sampleWater(const Collision &world)
{
    if (!world.submerged(feet+Up)) water = Immersion::Dry;
    else if (world.submerged(eye())) water = Immersion::Eyes;
    else if (world.submerged(feet + Up * (height()*.5f))) water = Immersion::Waist;
    else water = Immersion::Feet;
}

void Player::detach()
{
    ladderNormal = exitPush = Vec{};
    exitTime = grabTime = 0;
    water = Immersion::Dry;
}

void Traversal::CatchLadder(Player &p, const Collision &world)
{
    if (p.grabTime <= 0 || p.speed() < .1f || p.velocity.z > 0) return;
    Vec probe = simd_normalize(Vec{-p.velocity.x,-p.velocity.y,p.velocity.z}) * 10.f;
    Hit hit = world.sweep(p.feet,probe,p.height());
    if (!hit.ladder || hit.normal.z != 0) return;
    p.feet += probe * hit.fraction;
    p.ladderNormal = hit.normal;
    p.velocity = Vec{};
    p.grabTime = 0;
}

bool Traversal::Climb(Player &p, const Collision &world, const Controls &input, float dt)
{
    p.grabTime = std::max(0.f,p.grabTime-dt);
    Vec wish = AimMotion(input);
    Vec probe;
    if (p.climbing()) probe = -p.ladderNormal * 10.f;
    else if (simd_length_squared(wish) > .001f) probe = simd_normalize(wish) * 2.f;
    else return false;
    Hit hit = world.sweep(p.feet,probe,p.height());
    if (!hit.ladder || hit.normal.z != 0)
    {
        p.ladderNormal = Vec{};
        return false;
    }
    Vec n = hit.normal;
    bool floor = p.grounded || world.sweep(p.feet,-Up,p.height()).normal.z >= .7f;
    p.grounded = false;
    p.grabTime = p.exitTime = 0;
    if (input.jump)
    {
        p.ladderNormal = Vec{};
        p.velocity = n * 270.f;
        return false;
    }
    p.ladderNormal = n;
    Vec motion = wish * (input.duck ? 68.f : 200.f);
    float inward = -simd_dot(motion,n);
    Vec tangent = simd_cross(Up,n);
    float side = simd_dot(motion,tangent);
    if (inward > .707f * std::hypot(inward,side)) side *= .2f;
    p.velocity = tangent * side + Up * (motion.z + inward);
    if (floor && inward < 0) p.velocity += n * 200.f;
    return true;
}

bool Traversal::Swim(Player &p, const Collision &world, const Controls &input, float dt)
{
    if (p.exitTime > 0)
    {
        p.exitTime = p.water == Immersion::Dry ? 0 : std::max(0.f,p.exitTime-dt);
        if (p.water < Immersion::Waist) p.velocity.z -= 400.f*dt;
        p.velocity.xy = p.exitPush.xy;
        return true;
    }
    if (p.water < Immersion::Waist || input.slide.active) return false;
    p.grabTime = 0;
    if (p.water == Immersion::Waist) CheckLedge(p,world,input.yaw);
    float maxSpeed = input.walk ? 135.f : 260.f;
    Vec wish = AimMotion(input);
    float length = simd_length(wish);
    if (length > 0) wish *= maxSpeed / length;
    if (input.jump)
    {
        if (p.exitTime == 0) p.velocity.z = 100;
        wish.z += maxSpeed;
    }
    else if (length == 0) wish.z = -60;
    else wish.z += std::clamp(2*wish.z,0.f,maxSpeed);
    float speed = simd_length(p.velocity) * (1 - 4*dt);
    if (speed < .1f)
    {
        speed = 0;
        p.velocity = Vec{};
    }
    else p.velocity *= 1 - 4*dt;
    float target = .8f * std::min(maxSpeed,simd_length(wish));
    if (target > speed && target >= .1f)
        p.velocity += simd_normalize(wish) * std::min(target-speed,5*target*dt);
    return true;
}
