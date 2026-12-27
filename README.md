# caos-pebble

Build rules for Pebble watch apps in caos. Any project that `pebble build`
builds (a directory holding `package.json` and `wscript`) builds into a
`.pbw`, in two cached jobs: the SDK install, which depends on nothing but
its versions and so is shared by every app, and the build, which is short.

## Using the rules from another repository

Name `rules/app` by locator, pinned to a commit of this repository, and pass
your Pebble project. For example, as the `.caos-expr` of a directory in your
repository:

```text
run --base:@@=github:softmax-universe/caos-pebble?rev=<sha>&dir=rules/app --project:@=DEEP-DEPS/watch
```

Evaluating that directory builds the app: it gives the hash of a tree
holding `<name>.pbw` (`name` from `package.json`), `build.log` and
`timings.txt`. The SDK comes with the caos-pebble commit you pin, so moving
to a newer SDK is moving that pin. A locator descends through this
repository's evaluated root, so the rule arrives with its image and SDK in
place. [`demos/hello-pebble`](demos/hello-pebble/.caos-expr) is the same
thing with `DEPS` in place of a locator.

To build against another SDK, run the two rules underneath yourself (one
expression per line; a line cannot be wrapped):

```text
SDK=run --base:@@=github:softmax-universe/caos-pebble?rev=<sha>&dir=rules/sdk --version=<sdk> --tool-version=<pebble-tool>
run --base:@@=github:softmax-universe/caos-pebble?rev=<sha>&dir=rules/pbw --project:@=DEEP-DEPS/watch --sdk=$SDK
```

## The rules

| rule | takes | returns | re-runs when |
|---|---|---|---|
| [`rules/app`](rules/app/.caos-expr) | `project` | what `rules/pbw` returns, built against `rules/sdk` at SDK 4.44 and pebble-tool 5.5.1 | the project changes |
| [`rules/sdk`](rules/sdk/sdk.sh) | `version` (default `4.44`), `tool-version` (default `5.5.1`) | `pebble-sdk.tar`: pebble-tool, installed with uv, and the SDK `pebble sdk install` installs (sdk-core, its Python venv and node_modules, the ARM toolchain); `sdk.log` | a version changes, or this repository's image or rules do |
| [`rules/pbw`](rules/pbw/pbw.sh) | `project`, `sdk` | `<name>.pbw`, `build.log`, `timings.txt` | the project changes |
| [`rules/install`](rules/install/install.sh) | `root` (a `.pbw`, or what `rules/app` returns), `timeout` (default 300 s) | a tool's answer: `stdout`, `install.log`, `failed` when it did not install | every call (`request-id`) |

`rules/sdk` is the only job that downloads (PyPI, and Core Devices' SDK
server). Pin both versions: `latest` would be cached at whatever it meant
the first time. The tool and the SDK hold virtualenvs that name their own
absolute paths, so `rules/pbw` unpacks the tar at the same paths
`rules/sdk` installed it to; both take them from
[`rules/lib/pebble.sh`](rules/lib/pebble.sh).

Installing the SDK means accepting Pebble's
[terms of use](https://developer.repebble.com/legal/terms-of-use/index.html)
and [developer license](https://developer.repebble.com/legal/sdk-license/index.html);
`pebble sdk install` prints them and does not ask.

A warm `rules/pbw` run takes about 15 seconds, almost all of it unpacking
the SDK; the build itself takes about a second.

## What the image holds

[`images/pebble`](images/pebble/flake.nix): Python 3.13 and uv (for
pebble-tool), Node (the SDK's JS tooling, webpack for PebbleKit JS) and the
shell tools the rule scripts use. The SDK's toolchain is a prebuilt
generic-Linux binary, so the image adds the `/lib64` loader and the
libraries it links on `LD_LIBRARY_PATH`, as nix-ld does on NixOS, and a
world-writable `/var/tmp`, where pebble-tool links its data directory.

## How the repository is put together

The root [`.caos-expr`](.caos-expr) works as caos' own, caos-apple's and
caos-android's do. It mounts caos' core at `caos-core/`, from a pinned caos
rev, and runs caos' `deep-deps` over the tree, so any directory can name
what it depends on in a `DEPS` file and find it at `DEEP-DEPS/<name>`.

The root [`flake.lock`](flake.lock) is the one nixpkgs pin for every image
here. Move it with `caos-std/flake-update` on this directory.

## Not yet

- Running the app: the Pebble emulator (QEMU, which `pebble sdk install`
  also fetches) and screenshots, and installing on a watch through the
  phone app.
- PebbleKit JS with npm dependencies: `pebble build` runs npm for a
  project's `dependencies`, which works (workers have the network) but is
  not cached separately from the build.
- Alloy (Moddable JS) apps: untested.
