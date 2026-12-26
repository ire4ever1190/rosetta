# Rosetta

WIP Library for serialising Nim types. Supports hooks and middlewares to change behaviour in how types are serialised.
Is probably as fast/slow as `std/json`, so won't bother with benchmarks. Base idea is everything gets converted into
a base IR type so extending to new formats only requires a writer for that
