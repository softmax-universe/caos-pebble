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

## Installing on a watch

[`rules/install`](rules/install/.caos-expr) installs a built app through
the Pebble phone app's CloudPebble developer connection: pebble-tool and the
phone each connect out to Core Devices' relay
(`wss://cloudpebble-proxy.repebble.com/tool-v2`), so a worker reaches a
watch on any network. It is a tool rather than a build rule: it has an
effect, so every call runs (`request-id`), and it answers as caos' std tools
do, with `stdout` and `failed`.

Once:

1. On your own machine, sign in and write the secret into your caos secrets
   directory (caos SPEC.md, "Secrets"):

   ```bash
   nix run github:softmax-universe/caos-pebble#login -- --secrets-dir <your secrets directory>
   ```

   It runs `pebble login` (pebble-tool 5.5.1, with uv, against a HOME of its
   own, so your own pebble-tool data is untouched), which opens a browser;
   over SSH pass `--no-open-browser` and forward the port the sign-in
   returns to (`ssh -L 60000:localhost:60000`). Then it writes
   `data/pebble-login.json`, the `firebase_oauth_storage.json` that
   `pebble login` writes, and, if absent, the spec `pebble-login`:

   ```text
   name=pebble-login
   value:@=data/pebble-login.json
   reader:@@=git+https://github.com/softmax-universe/caos-pebble?ref=refs/heads/main&dir=rules/install
   ```

   The value sits under `data/` because `secrets-push` reads every
   top-level file as a spec. The file holds a refresh token, so this one
   copy keeps working; it is a login to your Pebble account, so it goes only
   in your secret store. Run it again to sign in afresh: it replaces the
   value and keeps the spec, entropy included.
2. Push the directory: `caos-cli secrets-push --dir=<your secrets directory>`.
   The reader grants the rule as committed in main's newest 20 commits, and
   the same tree wherever it is mounted; a grant does not follow the branch,
   so push again after `rules/install` or what it mounts changes.
3. On the phone, in the Pebble app: sign in to the same account (Settings,
   General), and with the watch connected turn on Dev Connection for it
   (Devices tab, the watch's menu).

Then, each time: build the app (`eval-path` the directory whose `.caos-expr`
runs `rules/app`, which gives a hash), and run the rule with that hash as
`root`, for example from a session that imported this repository at
`sources/caos-pebble/00-base`:

```text
run sources/caos-pebble/00-base/rules/install  root=<hash>
```

Once it is waiting (a few seconds in), turn Dev Connection off and on in the
Pebble app. The phone joins the relay when Dev Connection is turned on, not
while it stays on, so a tool that starts waiting after that is never paired.
The relay also keeps one waiting tool per account: a second install replaces
the first, which then ends with `Connection gracefully closed by peer`.

`root` may also be a single `.pbw`, as `<hash>/<name>.pbw`. A Pebble project
is refused: the job that holds your login runs nothing a caller wrote, and a
project's `wscript` is code, so building stays in `rules/app`. pebble-tool
waits for the phone without a limit of its own; the rule gives up after
`timeout` seconds and says whether the phone ever connected. The log starts
with the login's account (email, identity provider, user ID): the relay
pairs by user ID, so the phone must be signed in to that same account.

The LAN connection (`pebble install --phone <ip>`, port 9000 on the phone)
is not used: a worker cannot reach a phone on your home network.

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
here. Move it with `caos-std/flake-update` on this directory. The root
[`flake.nix`](flake.nix) also has the one package for your own machine,
`login` ([`login/`](login/login.sh)); the images read only the lock.

## Not yet

- Running the app: the Pebble emulator (QEMU, which `pebble sdk install`
  also fetches) and screenshots.
- `rules/install` has not yet installed on a real watch: it is checked up to
  the missing secret. Users report the iOS app's developer connection never
  reaching the relay (Rebble forum, June 2026); Android is untested too.
- PebbleKit JS with npm dependencies: `pebble build` runs npm for a
  project's `dependencies`, which works (workers have the network) but is
  not cached separately from the build.
- Alloy (Moddable JS) apps: untested.
