# Backtrace labels

No model. `body_label_repro.rb` (finding #21): `JavaNameMangler.decodeFrameTypeFromMangledName` maps `CLASS_MARKER` to `FrameType.MODULE` and `MODULE_MARKER` to `FrameType.CLASS` (lines 356-357, also on jruby-10.0, since 6db22de4e19 "Rework JVM name mangling for jitted Ruby scopes"). Only compiled bodies go through it, so backtraces and `caller_locations` show `<module:Kls>` for a class in the main script (compiled by default) or with `-X+C`. The ruby/spec examples "is <class:A> for a class body" pass because mspec loads spec files, which are interpreted.

| mode | main script | required file |
|---|---|---|
| default | swapped | right |
| `-X-C` | right | right |
| `-X+C` | swapped | swapped |
| `-Xjit.threshold=0` | swapped | right |
