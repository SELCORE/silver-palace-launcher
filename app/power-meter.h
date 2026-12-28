/* power-meter.h: watts from an energy counter that doesn't always move. Plain C so test/report-values.sh can run it anywhere.
 * macOS 27 freezes the CPU energy counters for apps without Apple's entitlement and lets them move while something like
 * Activity Monitor reads them. When a frozen counter moves again the jump can hold energy from a time nobody measured, and
 * dividing that by one 10 s step gave 592 W on a MacBook with an M5. So a step only counts when the counter also moved in
 * the step before it. */
#ifndef POWER_METER_H
#define POWER_METER_H

/* No Mac's CPU or GPU draws this much, a higher number is a broken reading */
#define POWER_MAX_W 400.0

typedef struct { int moving; } power_meter;   /* start with {0}: nothing known yet */

/* <joules> the counter went up by in <secs>. Returns watts, or -1 for "can't tell" */
static double power_meter_step(power_meter *m, double joules, double secs)
{
    int was = m->moving;
    m->moving = joules > 0;
    if (!was || !m->moving || !(secs > 0) || joules / secs > POWER_MAX_W) return -1;
    return joules / secs;
}

#endif
