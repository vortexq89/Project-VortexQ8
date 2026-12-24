# Short answers

Questions that people ask in their own words, each answered on one page. The pages are for subjects that the other sources explain only in parts, or under a name that a question does not use.

By VortexQ8. License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Share and adapt it freely, with credit.

`build_packs.py` builds these pages into the pack `how-to.md`, one page for each heading of the numbered file.

## Pages

- Use-after-free bugs in the Linux kernel
- Why time runs slower for a moving clock (Einstein and time dilation)
- Tell whether a picture was edited
- Write a GraphQL mutation
- What a handle is in Windows

## How the pages were checked

The kernel names and messages on the use-after-free page were compared with the Linux source and its documentation (KASAN, KFENCE, the slab options, the timer and reference count functions). The GraphQL schema and operations were validated and run with graphql-js, and the JavaScript was checked for syntax. The numbers on the time dilation page were calculated again from the formulas. The C example for Windows follows the Windows API reference and was not compiled.
