---
name: cpp-project-structure
description: Project layout rules for C++ modules and plugins. Use when adding a new src/<folder> or plugin/<name>, creating or renaming module files, choosing module or namespace names, or wiring a library or plugin into CMake.
---

# C++ Project Structure

Every folder under `src/` is one C++ module with a single public entry point, `Module.ixx`. The project name is `aspire`; `<folder>` below is the folder's name under `src/`.

## When to Use

- Adding a new `src/<folder>` library
- Adding, moving, or renaming files inside an existing `src/<folder>`
- Choosing a module name, partition name, or namespace
- Adding a new class, struct, or enum, or deciding which file a type belongs in
- Registering module sources in CMake
- Adding a plugin, or changing what a plugin exports

## Rules

| Rule | Summary |
|------|---------|
| **PS.1** | Each `src/<folder>` has exactly one `Module.ixx` that exports the module |
| **PS.2** | The module name is `<project name>.<folder name>` (e.g. `aspire.core`) |
| **PS.3** | The namespace is `<project name>::<folder name>` (e.g. `aspire::core`) |
| **PS.4** | Every other `.ixx` in the folder is a partition of that module: `<module name>:<partition>` |
| **PS.5** | `Module.ixx` re-exports every partition with `export import :<partition>;` and contains nothing else |
| **PS.6** | Consumers import the module (`import aspire.core;`), never a partition directly |
| **PS.7** | The top-level `src/Module.ixx` (`aspire`) re-exports each folder's module |
| **PS.8** | Folder names are lowercase single words, matching their module and namespace segment |
| **PS.9** | Each type (class, struct, or enum) gets its own partition file, named after the type |
| **PS.10** | Each plugin is a folder `plugin/<name>`, outside `src/`, built with `aspire_add_plugin(<name>)` |

## Layout

```
src/
  Module.ixx                 // export module aspire;  re-exports every folder
  core/
    CMakeLists.txt
    Module.ixx               // export module aspire.core;
    Vec2.ixx                 // export module aspire.core:vec2;
    Object.ixx               // export module aspire.core:object;
    test/
      CMakeLists.txt
      Object.test.cpp
```

## Module Interface (PS.1, PS.2, PS.5)

```cpp
// src/core/Module.ixx
export module aspire.core;

export import :object;
export import :vec2;
```

`Module.ixx` lists partitions in alphabetical order. Adding a file to the folder means adding its `export import` line here.

## Partitions (PS.3, PS.4)

```cpp
// src/core/Vec2.ixx
export module aspire.core:vec2;

export namespace aspire::core
{
    struct Vec2
    {
        float x{0.0F};
        float y{0.0F};
    };
}
```

- One partition per file; the file name is the `CamelCase` partition name and the partition name is its lowercase form (`Vec2.ixx` -> `:vec2`).
- Partitions import each other with `import :other;`, and import other project modules by their full name (`import aspire.string;`).
- Everything in the folder lives in `aspire::<folder>`, even when the file is a partition.

## One Type per File (PS.9)

Each class, struct, or enum is defined in its own partition, and the file is named after it: `Color` lives in `Color.ixx` (`:color`), `Transform` in `Transform.ixx` (`:transform`). A file never holds two unrelated types.

What may share a type's file is what exists only to serve that type:

- Its nested types, and its free functions: helpers (`Intersect` next to `Rect`) and JSON conversions (`to_json` and `from_json` next to the type they convert)
- Constants of that type (`White` next to `Color`)
- An alias that only names that type's contents (`DrawPrimitive`, the variant `DrawItem` holds, next to `DrawItem`)
- A helper class that exists only to implement or support the file's namesake type: `TemplateProperty`, the implementation of the `Property` interface, in `Property.ixx`, and `Creator` and `TemplateCreator`, which `ObjectFactory` uses to build objects, in `ObjectFactory.ixx`. If other code starts using a helper on its own, give it its own file.

```
src/graphics/
  Color.ixx        // Color, White, to_json/from_json for Color
  Rect.ixx         // Rect, Intersect, to_json/from_json for Rect
  Transform.ixx    // Transform
  DrawItem.ixx     // DrawPrimitive, DrawItem
```

Partitions import only what they use, so a type's file imports the partitions of the types it mentions. When two types seem to need each other, find the one-way order rather than forward-declaring a type in one partition and defining it in another: move what causes the cycle (a member, a `friend`, a back-pointer) until every import points the same way. Declarations split across partitions are legal, but are where GCC's module support is least reliable.


## Consuming Modules (PS.6, PS.7)

```cpp
// Anywhere outside the module: import the whole module
import aspire.core;

// DON'T: partitions are not importable outside their module
import aspire.core:vec2;  // ill-formed outside aspire.core
```

```cpp
// src/Module.ixx
export module aspire;

export import aspire.core;
export import aspire.parser;
```

## CMake

Each folder is one library named `<project name>-<folder name>`, with all `.ixx` files in a `CXX_MODULES` file set (including `Module.ixx`).

```cmake
# src/core/CMakeLists.txt
project(aspire-core)

add_library(${PROJECT_NAME})

target_sources(${PROJECT_NAME} PUBLIC
    FILE_SET cxx_modules TYPE CXX_MODULES FILES
        Module.ixx
        Object.ixx
        Vec2.ixx
)

add_subdirectory(test)
```

Tests live in `src/<folder>/test/`, named `<Partition>.test.cpp`, and link against `aspire-<folder>`. With one type per partition, that means one test file per type, such as `Color.test.cpp` and `Transform.test.cpp`. A test that needs several partitions together, such as filling a `DrawList` through `Collect`, goes in the test file of the partition that drives it.

## Plugins (PS.10)

A plugin is a shared library that `aspire::core::PluginLoader` loads at run time to register types with an `ObjectFactory`. It isn't an `aspire.*` module, so it lives in the top-level `plugin/` folder, beside `src/` and `app/`, and none of PS.1 to PS.9 apply to it.

```
plugin/
  CMakeLists.txt       // add_subdirectory(<name>) for each plugin
  demo/
    CMakeLists.txt     // aspire_add_plugin(demo Plugin.cpp)
    Plugin.cpp         // OnPluginLoad and OnPluginUnload
```

### CMake

`aspire_add_plugin` (in `cmake/aspire-plugin.cmake`) takes the plugin's short name, in lowercase words joined by `-`, and its sources:

```cmake
# plugin/demo/CMakeLists.txt
aspire_add_plugin(demo
    Plugin.cpp
)
```

From the name it makes everything the loader and the build rely on, so don't set these by hand:

| For `demo` | What |
|------------|------|
| `aspire-plugin-demo` | The target. Add sources or libraries to it like any other target; it already links `aspire-core`. |
| `aspire.plugin.demo.dll` / `.so` | The file. The loader only loads files named `aspire.plugin*`, so don't change `OUTPUT_NAME` or `PREFIX`. |
| `<aspire/plugin/demo/Export.hxx>` | The generated export header, private to the plugin. |
| `ASPIRE_PLUGIN_DEMO_EXPORT` | Its export macro: the name in uppercase with `-` as `_`, so `foo-bar` gives `ASPIRE_PLUGIN_FOO_BAR_EXPORT`. |

The plugin is built into `plugins/` beside `aspire-exe` and installed there too. Where `ASPIRE_PLUGINS_SUPPORTED` is off, as on Emscripten, `aspire_add_plugin` adds no target. Anything else that names a plugin's target must check it first. To load a plugin in a test, guard on it and pass the plugin's path in, as `src/core/test/CMakeLists.txt` does:

```cmake
if(ASPIRE_PLUGINS_SUPPORTED)
    add_dependencies(${PROJECT_NAME} aspire-plugin-demo)

    target_compile_definitions(${PROJECT_NAME} PRIVATE
        "ASPIRE_PLUGIN_DEMO_PATH=\"$<TARGET_FILE:aspire-plugin-demo>\""
    )
endif()
```

### Hooks

A plugin's symbols are hidden unless marked with its export macro. It exports two optional hooks, each with C linkage and the macro:

```cpp
// plugin/demo/Plugin.cpp
#include <aspire/plugin/demo/Export.hxx>
#include <nameof.hpp>

import std;
import aspire.core;

namespace
{
    class Greeter : public aspire::core::Object
    {
    };

    constexpr std::string_view GreeterName = "aspire.plugin.demo.Greeter";
}

extern "C" ASPIRE_PLUGIN_DEMO_EXPORT auto OnPluginLoad(aspire::core::ObjectFactory& factory) -> void
{
    factory.registerObject<Greeter>(GreeterName);
}

extern "C" ASPIRE_PLUGIN_DEMO_EXPORT auto OnPluginUnload(aspire::core::ObjectFactory& factory) -> void
{
    factory.unregisterObject<Greeter>(GreeterName);
}
```

- **`OnPluginUnload` unregisters everything `OnPluginLoad` registered.** The factory keeps code from the plugin for each type, and the plugin's library is unmapped right after the hook returns.
- **Objects made from a plugin's types must be destroyed before the plugin is unloaded**, for the same reason.
- **Include `<nameof.hpp>` in any file that calls `registerObject` or `unregisterObject`.** MSVC can't build them from the module's global fragment alone. Tests in `src/` already do this.
- **Put `#include`s before the `import`s.**
- **Name registered types after the plugin**, as `aspire.plugin.demo.Greeter` is, so two plugins can't register the same name.
- **Keep the plugin's own types in an anonymous namespace.** Nothing outside the plugin can name them.

## Anti-Patterns

- A folder without `Module.ixx`, or with more than one primary module interface
- Module names that don't match the folder (`aspire.coreutils` in `src/core`)
- Namespaces that differ from the module path (`namespace aspire { ... }` in `src/core`)
- Code, declarations, or namespaces inside `Module.ixx` beyond `export import` lines
- Partitions that are not re-exported from `Module.ixx`
- Importing partitions from outside their module
- Nested folders under `src/<folder>` other than `test/`
- Several types in one partition, or a catch-all file such as `Types.ixx` or `Common.ixx` (PS.9)
- A type forward-declared in one partition and defined in another (PS.9)
- A plugin under `src/`, or one built with `add_library` instead of `aspire_add_plugin` (PS.10)
- A plugin hook without `extern "C"` or the plugin's export macro, or an `OnPluginUnload` that leaves types registered (PS.10)

## Checklist

- [ ] `src/<folder>/Module.ixx` exists and declares `export module aspire.<folder>;`
- [ ] Every other `.ixx` declares `export module aspire.<folder>:<partition>;`
- [ ] `Module.ixx` has an `export import :<partition>;` for each partition
- [ ] All declarations are in `aspire::<folder>`
- [ ] Each class, struct, or enum has its own `<Type>.ixx` partition, holding only that type and what serves it, including helper classes nothing else uses
- [ ] All `.ixx` files are listed in the folder's `CXX_MODULES` file set
- [ ] `src/Module.ixx` re-exports `aspire.<folder>`
- [ ] Tests are under `src/<folder>/test/`

For a plugin:

- [ ] It's in `plugin/<name>/`, and `plugin/CMakeLists.txt` adds it
- [ ] Its `CMakeLists.txt` calls `aspire_add_plugin(<name> ...)` and sets no output name or prefix
- [ ] Its hooks are `extern "C"` and marked with `ASPIRE_PLUGIN_<NAME>_EXPORT` from `<aspire/plugin/<name>/Export.hxx>`
- [ ] `OnPluginUnload` unregisters every type `OnPluginLoad` registered
- [ ] Anything else that names its target checks `ASPIRE_PLUGINS_SUPPORTED`
