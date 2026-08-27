# Blueprints

One file per approved find, written by the agent from the pipeline card's
**"Ta fram blueprint"** button, and read back by the **"Köa bygguppdrag"**
button that builds against it.

A blueprint is a build spec, not a pitch: the smallest version worth having,
the exact files it creates under `products/<slug>/`, what "done" means and
how it is checked, and what v1 deliberately does not do.

These files sync to the admin's "Rapporter & utkast" like every other report,
so a blueprint can be read and judged from the phone before any code is written.
