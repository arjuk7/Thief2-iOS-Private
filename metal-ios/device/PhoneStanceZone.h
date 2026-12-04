#pragma once
#include <math.h>

typedef struct {
    float x, y, width, height;
} PhoneStanceRect;

/* Coordinates are points in the full landscape window, including the bottom and right insets. */
static inline PhoneStanceRect PhoneStanceZone(float right, float bottom, float width, float height)
{
    float w = fminf(width * 0.15f, 144.0f);
    float h = fminf(height * 0.18f, 80.0f);
    PhoneStanceRect rect = {right - w, bottom - h, w, h};
    return rect;
}
