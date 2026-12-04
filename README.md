# Pi SBX

Run the [Pi coding agent](https://github.com/earendil-works/pi) in a local
Docker Sandbox. The kit keeps Gemini and GitHub credentials on the host and uses
a separate OpenAI OAuth login inside the sandbox.

| Credential          | How it works                                                                                                                                       |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- |
| OpenAI OAuth        | Use Pi’s `/login openai` → **Sign in with ChatGPT**. Pi stores the access and refresh tokens inside the sandbox.                                   |
| Gemini API key      | Store it as the `google` service secret. Pi sees a `GEMINI_API_KEY` placeholder; the proxy injects the key on `generativelanguage.googleapis.com`. |
| GitHub access token | Store it as the `github` service secret. The proxy authenticates `gh` API requests with Bearer auth and Git HTTPS requests with Basic auth.        |

## Start a sandbox

Install [Docker Sandboxes](https://docs.docker.com/ai/sandboxes/install/) and
check that the standalone `sbx` CLI can reach its local daemon. This kit uses
`sbx`, not `docker run` or `docker sbx`.

From this directory, run:

```sh
sbx ls
sbx kit validate ./kit

# Enter each secret at its prompt. These entries are global by default.
sbx secret set google
sbx secret set github

# Replace this path with the Git repository Pi should work on.
sbx create --name pi-dev --clone ./kit /path/to/git/repo
sbx run --name pi-dev
```

Use a fine-grained GitHub personal access token limited to the repositories and
permissions you need. Start with read access. Store the secrets before creating
the sandbox; if you add a credential binding later, recreate the sandbox. The
`--clone` flag gives Pi a private checkout, so its edits do not go straight into
your host working tree. To start without a host workspace, omit both `--clone`
and the repository path from `sbx create`.

In Pi, run `/login openai` and choose **Sign in with ChatGPT**. Open the login
link in your host browser. If the browser cannot reach the sandbox callback,
paste the full final redirect URL into Pi. Use `/model` to select an `openai` or
`google` model. No `/login` is needed for Gemini.

## Work on multiple repos in one sandbox

Use one persistent sandbox for repositories you trust equally. Create it without
`--clone` or a workspace path, then clone each repository inside the sandbox.
The checkouts live in the guest and are not linked to host working trees.

```sh
# On the host, from this directory, after storing any needed sbx secrets:
sbx create --name pi-shared ./kit
sbx exec -it pi-shared -- sh

# Inside the sandbox (replace the example repository URLs):
mkdir -p "$HOME/src"
git clone https://github.com/OWNER/repo-a.git "$HOME/src/repo-a"
git clone https://github.com/OWNER/repo-b.git "$HOME/src/repo-b"
cd "$HOME/src/repo-a"
pi
```

To switch repos, exit Pi, `cd` into the other checkout, and start `pi` again. To
come back later, run `sbx exec -it pi-shared -- sh` from the host and open Pi in
the repo you want.

Run `/login openai` once in `pi-shared`; both checkouts use the same guest Pi
login. Stopping and restarting the sandbox preserves that login and both
checkouts. A new sandbox, even one recreated with the same name, needs its own
OpenAI login. Gemini and GitHub still use the host-stored `sbx` credentials.

Code running in any checkout can read the other guest checkouts and use the
sandbox’s configured credentials. Use separate sandboxes if the repos need to be
isolated from one another. Before removing `pi-shared`, push or export any work
you want to keep.

## Mount host workspaces directly

To work on existing host checkouts instead of cloning them inside the sandbox,
omit `--clone` and pass each workspace as `HOST_PATH:GUEST_PATH`. Run this on
the host from this directory, replacing the example repo paths:

```sh
sbx create --name pi-work ./kit \
  "$HOME/dev/repo-a:/workspace/repo-a" \
  "$HOME/dev/repo-b:/workspace/repo-b"

# Start Pi in either mounted workspace:
sbx exec -it -w /workspace/repo-a pi-work -- pi
sbx exec -it -w /workspace/repo-b pi-work -- pi
```

**These mounts are writable by default.** Changes Pi makes appear immediately in
your host checkout. The sandbox can also read uncommitted and untracked files in
each mounted repo. To share a checkout without allowing writes, append `:ro`,
for example `"$HOME/dev/repo-b:/workspace/repo-b:ro"`. Use `--clone` instead if
you want Pi to edit a private copy.

Workspace mounts are set at creation. To change the list, create a new sandbox
with the paths you want. Both workspaces in `pi-work` share one OpenAI login,
but `pi-work` does not inherit the login from another sandbox.

## Copy host Pi settings and add-ons

After creating the sandbox, run this on the host:

```sh
./scripts/copy-pi-config.sh           # defaults to pi-dev
./scripts/copy-pi-config.sh my-sandbox # use a different sandbox name
```

The script copies `settings.json`, `keybindings.json`, `extensions/`, and
`skills/` from your host Pi agent directory into the guest’s Pi agent directory.
It uses `PI_CODING_AGENT_DIR` when set on each side, otherwise `~/.pi/agent`. It
skips missing items and does not copy `auth.json`. Review the files first:
matching guest files can be overwritten, and extensions run as code inside the
sandbox. Run `/reload` in Pi after copying.

Skills stored separately in `~/.agents/skills/` are not copied automatically.
Adjust any host-only paths in the imported settings and install package
dependencies inside the guest. This kit does not allow npm registry traffic by
default.

To share settings and add-ons with a specific repo instead, commit
`.pi/settings.json`, `.pi/extensions/`, and `.pi/skills/` there. They’ll be
available in the `--clone` checkout after you trust the project in Pi.

## Check authentication

Send a short prompt with one `openai` model and one `google` model. While Pi is
running, use a second host terminal to test both GitHub paths against a
**private** repository the token can read:

```sh
sbx exec pi-dev -- gh api repos/OWNER/PRIVATE_REPO --jq .full_name
sbx exec pi-dev -- env GIT_TERMINAL_PROMPT=0 git ls-remote https://github.com/OWNER/PRIVATE_REPO.git HEAD
```

The v3 validation command needs a Docker builder that supports OCI export.
Run live authentication checks with your own credentials. The image tracks
`latest`. Pin an image digest if you need reproducible Pi versions.

## Credential boundaries

- **OpenAI OAuth is not host-only.** Guest processes can read Pi’s OAuth tokens.
  Use this login only in a sandbox whose code and extensions you trust. Do not
  mount your host `~/.pi` or copy its `auth.json`. Docker’s
  `sbx secret set openai --oauth` is documented for Codex and is not a drop-in
  for Pi’s `openai` sign-in. A host-side inference gateway would be a separate
  integration if no real credential can enter the guest.
- **The proxy hides the Gemini and GitHub secret values, not their
  permissions.** Guest processes can still make authenticated requests to the
  configured hosts. Don’t mount `~/.config/gh` or pass real keys as guest
  environment variables.
- **SSH agent forwarding is optional.** If forwarding is enabled and a host
  agent is available, the kit lets the running sandbox authenticate as
  `git@github.com`. Private keys stay on the host, but sandbox processes can
  use loaded keys to access GitHub repositories those keys permit. For
  HTTPS-only access, disable forwarding with
  `sbx settings set ssh.agentForwardingEnabled false`.

When you’re done, `sbx stop pi-dev` preserves the sandbox for later.
`sbx rm pi-dev` removes its private checkout and guest login state; save any
wanted work first. Removing a sandbox does not remove the host’s stored secrets
or revoke credentials at the provider.

See Docker’s
[credential management docs](https://docs.docker.com/ai/sandboxes/security/credentials/)
and the
[upstream Pi kit](https://github.com/docker/sbx-kits-contrib/tree/main/pi) for
more details.
