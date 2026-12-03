#pragma once
#include <math.h>

typedef struct {
    float x, y, width, height;
} PhoneStanceRect;

/* Coordinates are points in the game window's landscape safe area. */
static inline PhoneStanceRect PhoneStanceZone(float right, float bottom, float width, float height)
{
    float w = fminf(width * 0.26f, 240.0f);
    float h = fminf(height * 0.24f, 120.0f);
    PhoneStanceRect rect = {right - w, bottom - h, w, h};
    return rect;
}
