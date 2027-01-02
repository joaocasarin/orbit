# Your own Orbit

The published Orbit trusts one catalog, signed with its author's key, so it won't offer your moon. Orbit has the MIT license: you can fork it, point it at a catalog of yours and sign that catalog with your own key. Keep the `LICENSE` file, with its copyright notice, in your copy.

You don't need this to test a moon on your Mac. [Try it in Orbit](build-a-moon.md#try-it-in-orbit) does the same with a local key and server. This guide is for an Orbit you want to keep using or give to other people.

## Build it

First publish your moon as described in [Release](build-a-moon.md#release), and fork Orbit on GitHub. The fork must be public for the catalog's address to work. Run the commands below in your clone of the fork, with your username in place of `octocat`.

1. Create your signing key. The command saves the private key in the file and prints the public one, which you need in step 5:

   ```bash
   scripts/catalog.sh key ~/orbit-catalog.pem
   ```

   The key is an unencrypted Ed25519 PEM, so one made with `openssl` also works. `scripts/catalog.sh public <file>` prints its public key. The script needs the tools listed in [Try it in Orbit](build-a-moon.md#try-it-in-orbit).

   Keep a copy of the file somewhere safe and never commit it. Anyone who has it can sign moons that your Orbit will run. If you lose it, you have to build a new Orbit with another key.

2. In Xcode, select the **Orbit** target and change the **Release** value of `ORBIT_CATALOG_URL` in its build settings:

   ```
   https://raw.githubusercontent.com/octocat/orbit/catalog/catalog.json
   ```

3. Create an empty `catalog` branch, in a folder next to your clone:

   ```bash
   git worktree add --orphan -b catalog ../orbit-catalog
   ```

   If your fork copied the author's `catalog` branch, delete it first, on GitHub and in your clone.

4. Sign the catalog and publish it. Use the same zip you uploaded to the moon's release:

   ```bash
   scripts/catalog.sh sign ~/orbit-catalog.pem ../orbit-catalog/catalog.json \
       https://github.com/octocat/awake ~/Awake/build/awake.zip
   git -C ../orbit-catalog add catalog.json
   git -C ../orbit-catalog commit -m "Publish the catalog"
   git -C ../orbit-catalog push -u origin catalog
   ```

   Each run writes the whole catalog again. With more than one moon, list all of them, as pairs of repository and zip.

5. Build the installer with your public key in place of `<public key>`:

   ```bash
   ORBIT_CATALOG_KEY="<public key>" scripts/build-dmg.sh 0.0.1
   ```

   It creates `build/Orbit-0.0.1.dmg`. Install it as the [README](../../README.md#install) describes. Your moon is in **Find Moons**.

For a new version of a moon, publish its release and repeat step 4. Orbit itself doesn't need to be built again.

Your Orbit and the published one have the same bundle ID and use the same folder, so keep only one of them installed. If you give yours to other people, make it a separate app: change `PRODUCT_BUNDLE_IDENTIFIER` in the Orbit target, both folder names in [`Folders.swift`](../../Orbit/System/Folders.swift), and the bundle ID in [`CrashLogTests.swift`](../../OrbitTests/CrashLogTests.swift), which must match the app's. Also change the address behind the Get Orbit button, in [`CatalogRowView.swift`](../../Orbit/UI/CatalogRowView.swift), to your fork's releases.

## Publish the catalog automatically

The `Catalog` workflow can do step 4 for you, and look for new versions of your moons every hour. Set it up like this:

1. Bring the workflow into your `catalog` branch and list your moons in `moons.txt`, one repository address per line:

   ```bash
   git -C ../orbit-catalog fetch https://github.com/joaocasarin/orbit catalog
   git -C ../orbit-catalog checkout FETCH_HEAD -- .github
   echo https://github.com/octocat/awake >../orbit-catalog/moons.txt
   git -C ../orbit-catalog add .github moons.txt
   git -C ../orbit-catalog commit -m "Publish the catalog automatically"
   ```

2. In your fork's `main` branch, change `joaocasarin` to your username in the `uses:` line of [`.github/workflows/catalog.yml`](../../.github/workflows/catalog.yml). Commit it.
3. Under **Settings › Secrets and variables › Actions**, save the content of `~/orbit-catalog.pem` as the secret `ORBIT_CATALOG_PRIVATE_KEY` and the public key as the variable `ORBIT_CATALOG_KEY`. Without the variable the job is skipped.
4. In the **Actions** tab, enable the workflows, which GitHub keeps off in a fork. Enable the **Catalog** workflow itself there too, or its schedule doesn't run. GitHub also turns schedules off in any public repository after 60 days without activity. **Enable workflow** brings it back.
5. Give your fork a release of its own, not a pre-release, with a tag such as `v0.0.1`. The Release workflow publishes one when you push to a `release` branch. Its **Run workflow** button only makes pre-releases. Commit the change to `ORBIT_CATALOG_URL` from step 2 of the list above first, or that Orbit gets the author's catalog address.

   ```bash
   git push origin main
   git push origin main:release
   ```

6. When the release is published, push the `catalog` branch. Before that, the workflow would replace the catalog you made by hand with an empty one:

   ```bash
   git -C ../orbit-catalog push -u origin catalog
   ```

The workflow is in two files. The one in the `catalog` branch does the work, and runs at once when you push a change to `moons.txt`. GitHub runs schedules only from the default branch, so the one in `main` calls it every hour, after each run of the Release workflow and from its **Run workflow** button. Both sign with `scripts/catalog.sh` from `main`.

The workflow reads the GitHub releases described in [Release](build-a-moon.md#release) and lists the newest version of each moon that your Orbit can run. A moon's release must have only one `.zip`, and pre-releases are ignored. A moon is listed only when your newest release is at least its `OrbitMinimumVersion`.

After the workflow publishes, `../orbit-catalog` is behind. Run `git -C ../orbit-catalog pull` before you edit `moons.txt` there.

The catalog always matches `moons.txt`, so an empty file publishes an empty catalog. The workflow writes `catalog.json` only when what it lists changes. After you change the key, delete `catalog.json` from the branch, so that it is signed again.
