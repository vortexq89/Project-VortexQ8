/* A library that runs inside the practice target.
 * Build: gcc -shared -fPIC -o inside.so inside.c -ldl
 * Run:   G_GAME=0x4040 TAKE_DAMAGE=0x1189 LD_PRELOAD=./inside.so ./target
 * (use the two addresses that `nm target` prints on your machine)
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <link.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

struct player { int id; float x, y, z; int health; int max_health; char name[16]; };
struct game   { int tick; struct player *local; };

static uintptr_t base;
static struct game *game;
static void (*take_damage)(struct player *, int);

static int first_module(struct dl_phdr_info *info, size_t size, void *data)
{
    (void)size; (void)data;
    base = info->dlpi_addr;          /* the first entry is the main program */
    return 1;                        /* stop after it */
}

__attribute__((constructor))
static void start(void)
{
    const char *g = getenv("G_GAME"), *t = getenv("TAKE_DAMAGE");
    if (!g || !t)
        return;                      /* not our target: stay passive */
    dl_iterate_phdr(first_module, NULL);
    game        = (struct game *)(base + strtoul(g, NULL, 16));
    take_damage = (void (*)(struct player *, int))(base + strtoul(t, NULL, 16));
    fprintf(stderr, "[inside] base %#lx\n", (unsigned long)base);
}

/* The target calls sleep() once per loop: our "once per frame" hook. */
unsigned int sleep(unsigned int seconds)
{
    static unsigned int (*real_sleep)(unsigned int);
    if (!real_sleep)
        real_sleep = dlsym(RTLD_NEXT, "sleep");

    struct player *p = game ? game->local : NULL;
    if (p && p->health < 50) {
        fprintf(stderr, "[inside] health %d is low, healing through the game's own function\n", p->health);
        take_damage(p, -(p->max_health - p->health));   /* negative damage heals */
    }
    return real_sleep(seconds);
}
