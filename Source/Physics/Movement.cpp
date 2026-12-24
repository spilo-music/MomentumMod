#include "Traversal.hpp"
#include <algorithm>
#include <cmath>

namespace
{
constexpr float Walkable = .7f;
constexpr float Gravity = 800;
constexpr float Step = 18;
constexpr Vec Up{0,0,1};

Vec Clip(Vec velocity, Vec normal)
{
    Vec out = velocity - normal * simd_dot(velocity,normal);
    return out - normal * std::min(simd_dot(out,normal), 0.f);
}

void Accelerate(Player &p, Mode mode, Controls input, float dt)
{
    if (p.grounded)
    {
        float speed = p.speed();
        float drop = std::max(speed,75.f) * 4 * dt;
        if (speed > 0) p.velocity *= std::max(0.f, speed-drop) / speed;
    }
    Vec wish = input.wish;
    wish.z = 0;
    if (simd_length_squared(wish) < .001f) return;
    Vec direction = simd_normalize(wish);
    float speed = 260;
    if (p.grounded && p.crouched) speed *= .34f;
    else if (input.walk) speed = 135;
    float cap = p.grounded ? speed : 30;
    float remaining = cap - simd_dot(direction,p.velocity);
    float acceleration = p.grounded ? 5 : (mode == Mode::Bhop ? 1000 : 150);
    float friction = !p.grounded && p.velocity.z > 0 && p.velocity.z <= 140 ? .25f : 1.f;
    p.velocity += direction * std::clamp(remaining, 0.f, acceleration * speed * dt * friction);
}

bool Slide(Player &p, const Collision &world, float time)
{
    Vec planes[5];
    int count = 0;
    Vec initial = p.velocity;
    bool blocked = false;
    for (int bump = 0; bump < 8 && time > 0; ++bump)
    {
        Vec delta = p.velocity * time;
        if (simd_length_squared(delta) < 1e-12f) break;
        Hit hit = world.sweep(p.feet,delta,p.height());
        if (hit.inside)
        {
            p.velocity = Vec{};
            return true;
        }
        if (hit.fraction > 0)
        {
            p.feet += delta * hit.fraction;
            count = 0;
        }
        if (hit.fraction == 1) break;
        blocked = true;
        Vec n = hit.normal;
        if (n.z > .001f && n.z < Walkable) p.surfing = true;
        time *= 1 - hit.fraction;
        if (count == 5)
        {
            p.velocity = Vec{};
            break;
        }
        planes[count++] = n;
        Vec next{};
        bool found = false;
        for (int i = 0; i < count; ++i)
        {
            Vec candidate = Clip(p.velocity, planes[i]);
            bool valid = true;
            for (int j = 0; j < count; ++j)
                if (i != j && simd_dot(candidate,planes[j]) < -.0001f) valid = false;
            if (valid)
            {
                next = candidate;
                found = true;
                break;
            }
        }
        if (!found && count == 2)
        {
            Vec edge = simd_cross(planes[0],planes[1]);
            if (simd_length_squared(edge) > 1e-8f)
            {
                edge = simd_normalize(edge);
                next = edge * simd_dot(edge,p.velocity);
            }
        }
        if (simd_dot(next,initial) <= 0)
        {
            p.velocity = Vec{};
            break;
        }
        p.velocity = next;
    }
    return blocked;
}

void Walk(Player &p, const Collision &world, float dt)
{
    Player start = p;
    if (!Slide(p,world,dt)) return;
    Player raised = start;
    Vec rise = Up * (Step + .03125f);
    Hit ceiling = world.sweep(start.feet,rise,p.height());
    if (ceiling.inside || ceiling.fraction == 0) return;
    raised.feet += rise * ceiling.fraction;
    Slide(raised,world,dt);
    Hit floor = world.sweep(raised.feet,-rise,p.height());
    if (floor.normal.z < Walkable) return;
    raised.feet -= rise * floor.fraction;
    if (simd_distance_squared(start.feet.xy,raised.feet.xy) > simd_distance_squared(start.feet.xy,p.feet.xy))
    {
        raised.velocity.z = p.velocity.z;
        p = raised;
    }
}
}

void Player::tick(const Collision &world, Mode mode, Controls input)
{
    float dt = float(interval(mode));
    sampleWater(world);
    if (input.duck != crouched)
    {
        Vec adjust = (grounded || climbing() || water >= Immersion::Waist) ? Vec{} : Up * (input.duck ? 17.f : -17.f);
        if (!world.sweep(feet + adjust,Vec{},input.duck ? 45 : 62).inside)
        {
            crouched = input.duck;
            feet += adjust;
            sampleWater(world);
        }
    }
    surfing = false;
    if (Traversal::Climb(*this,world,input,dt))
    {
        Slide(*this,world,dt);
        sampleWater(world);
        return;
    }
    if (Traversal::Swim(*this,world,input,dt))
    {
        if (grounded && velocity.z <= 0) Walk(*this,world,dt);
        else Slide(*this,world,dt);
        sampleWater(world);
        grounded = velocity.z <= 0 && world.sweep(feet,-Up,height()).normal.z >= Walkable;
        if (grounded) velocity.z = 0;
        return;
    }
    float gravity = input.slide.noGravity ? 0 : Gravity;
    if (input.slide.active)
    {
        input.jump &= input.slide.allowJump && !input.slide.stick;
        grounded = input.jump && velocity.z <= 140 && world.sweep(feet,-Up,height()).normal.z >= Walkable;
    }
    velocity.z -= gravity * dt * .5f;
    if (grounded && input.jump)
    {
        grounded = false;
        velocity.z += std::sqrt(2 * Gravity * 57) - gravity * dt * .5f;
        Vec lift = Up * 1.5f;
        if (world.sweep(feet,lift,height()).fraction == 1) feet += lift;
    }
    if (grounded) velocity.z = 0;
    Accelerate(*this,mode,input,dt);
    float limit = mode == Mode::Bhop ? 100000.f : 3500.f;
    for (int i = 0; i < 3; ++i) velocity[i] = std::clamp(velocity[i],-limit,limit);
    bool walking = grounded;
    if (grounded) Walk(*this,world,dt);
    else Slide(*this,world,dt);
    float reach = grounded ? Step + .03125f : 1.f;
    Hit floor = world.sweep(feet,-Up * reach,height());
    grounded = !input.slide.active && velocity.z <= 140 && floor.normal.z >= Walkable;
    if (grounded)
    {
        feet -= Up * (reach * floor.fraction);
        velocity.z = 0;
        surfing = false;
    }
    else
    {
        if (walking) grabTime = .1f;
        if (simd_length_squared(input.wish) > 0) Traversal::CatchLadder(*this,world);
    }
    sampleWater(world);
    if (!grounded && !climbing() && water < Immersion::Waist) velocity.z -= gravity * dt * .5f;
}
