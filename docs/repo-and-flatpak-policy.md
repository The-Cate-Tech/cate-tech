# PetraOS Repository and Flatpak Policy

**Status:** working draft. Implemented as `kickstart/ks-repos-section.cfg`, which has **not** been tested on a real install. Nothing here is proven until it passes a VM kickstart install.

## Principles

- Telemetry-free and security-focused, so every default repo has to justify itself.
- Trust is pinned by GPG key fingerprint. `--nogpgcheck` is never used.
- Anything a newcomer needs "just works" out of the box. Anything that widens the trust surface is opt-in.

## Default-on repositories

| Repo | Why |
|------|-----|
| CRB | Build dependencies needed by EPEL and RPM Fusion |
| EPEL 10 | Largest package source after BaseOS/AppStream. `epel-testing` stays **off** in shipped images |
| RPM Fusion free + nonfree | Codecs, Steam and NVIDIA driver packaging |
| Flathub (filtered) | Only for apps that genuinely need Flatpak. See below |

Order matters in the kickstart: CRB and EPEL first, then RPM Fusion.

## Shipped disabled (opt-in)

Brave and VSCodium are written as `enabled=0` repo files. Stubs exist for NVIDIA (rhel10), Tailscale, Proton VPN and Jellyfin, pending verified EL10 URLs and keys from each vendor's docs. Tailscale, Proton VPN and Jellyfin are expected to be wired into the Server edition's first-run flow.

## Excluded

- **Random COPR repos:** unsigned trust in one individual's builds. Rebuild what's needed under the project's own account.
- **ELRepo `kernel-ml`:** contradicts the stability goal. ELRepo driver kmods may still be useful (check EL10 status).
- **Microsoft repos:** VSCodium is the opt-in alternative.
- **Terra:** EL10 support unconfirmed and Fedora-centric.

## Hard rules

1. **No nonfree packages on the ISO.** Ship the release RPMs and fetch at install time.
2. **Every repo has `gpgcheck=1`.** The setup script flags any repo file with `gpgcheck=0`.
3. **Strip `countme`.** EPEL's repo file typically ships `countme=1`, an anonymous weekly ping. It is removed to stay consistent with the telemetry-free claim. (Confirm with `grep -r countme /etc/yum.repos.d`.)
4. **Pick one NVIDIA source** (RPM Fusion akmods *or* NVIDIA's own repo) and don't mix them.

## Flatpak policy

Desktop edition only. The Server edition skips Flatpak entirely.

- **Preinstalled:** Flatseal, Steam, Proton VPN.
- **Allowed but not installed:** Heroic, ProtonUp-Qt, Alpaca.
- **Mechanism:** Flathub remote filtered by `/etc/flatpak/flathub.filter` (`deny *`, allow all runtimes, allow listed app IDs). Preinstall happens via a first-boot service, not `flatpak preinstall`, so it works regardless of EL10's Flatpak version.
- The filter is a **curation default, not a security boundary**. Root can remove it. Don't describe it as a restriction in user-facing docs.
- Apps in the allow-list are still built and signed by Flathub and app maintainers. Vet each entry, including `flatpak info --show-permissions <id>`, before approving it.
- Considered and deferred: hosting a Petra-curated OSTree remote (real supply-chain control, permanent maintenance burden).

## Mechanism

`kickstart/ks-repos-section.cfg` writes an idempotent script to `/usr/libexec/petra-setup-repos` and runs it at install. If any network step fails, a stamp file (`/var/lib/petra/setup-incomplete`) remains and a oneshot unit retries every boot until everything succeeds.

## Open items (must be resolved before this ships)

- [ ] Pin RPM Fusion free and nonfree key fingerprints (`RPMF_FREE_FPR`, `RPMF_NONFREE_FPR`).
- [ ] Verify EL10 repo URLs and keys: NVIDIA, Tailscale, Proton VPN, Jellyfin, Brave, VSCodium.
- [ ] Verify Flatpak filter syntax and rule precedence (`man flatpak-remote-modify`) against `flatpak remote-ls flathub`.
- [ ] Confirm RPM Fusion key filename pattern and that the release RPM's signature verifies after key import.
- [ ] Confirm Flatpak app IDs with `flatpak search`.
- [ ] Flatpak Steam controller support: check whether `steam-devices` exists for EL10 in RPM Fusion nonfree, otherwise ship our own udev rules.
- [ ] Confirm desktop-edition detection (`plasma-workspace` installed) matches the comps groups.
- [ ] Stand up Petra's own signed repo (`petra-release`, logos, android-tools, ksshaskpass and git-identity fixes, later Xodus).
- [ ] VM test: full kickstart install, then again with the network unplugged to confirm the retry path.

## Contributor note

GitHub rejects pushes whose commits expose a private email address (error `GH007`). Commit with the account's `users.noreply.github.com` address, set per repo with `git config user.email`, not the private alias.
