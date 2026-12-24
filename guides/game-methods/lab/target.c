/* A tiny "game" to practise on. Build: gcc -O1 -o target target.c */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

struct player {
    int   id;
    float x, y, z;
    int   health;
    int   max_health;
    char  name[16];
};

struct game {
    int            tick;
    struct player *local;
};

struct game g_game;

__attribute__((noinline))
void take_damage(struct player *p, int amount)
{
    p->health -= amount;
    if (p->health <= 0)
        p->health = p->max_health;
}

int main(void)
{
    struct player *p = calloc(1, sizeof *p);
    p->id = 1;
    p->health = p->max_health = 100;
    strcpy(p->name, "Hero");
    g_game.local = p;

    setvbuf(stdout, NULL, _IOLBF, 0);
    for (;;) {
        g_game.tick++;
        p->x += 0.5f;
        take_damage(p, 7);
        printf("tick %d  %s  health %d/%d  x %.1f\n",
               g_game.tick, p->name, p->health, p->max_health, p->x);
        sleep(1);
    }
}
