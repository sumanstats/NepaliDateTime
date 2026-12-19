# Releasing NepaliDateTime to CPAN

Step-by-step guide for the maintainer. Work from the repository root
(a clean checkout with no build artifacts).

## One-time setup (already done)

- A PAUSE account: <https://pause.perl.org>. 
- Install the release tooling once:

      cpanm CPAN::Uploader        # for the fast `cpan-upload` path below
      cpanm Test2::Suite          # test dependency (Test2::V1)

## Every release

### 1. Prepare the content

- All changes committed and tests green (`prove -Ilib t/*.t`).
- `$VERSION` bumped consistently in all four modules
  (`lib/NepaliDateTime.pm`, `lib/NepaliDateTime/Date.pm`,
  `lib/NepaliDateTime/Data.pm`, `lib/NepaliDateTime/DateTime.pm`).
- Regenerate `README.md` from `lib/NepaliDateTime.pm` POD:
  `perl tools/gen_readme.pl` (or `make readme`, requires `Pod::Markdown`).
- A new entry at the top of `Changes` with the version and today's date.

### 2. Clean the tree

    git status                 # nothing uncommitted that should be shipped
    # in bash shell
    make realclean 2>/dev/null || rm -rf Makefile MYMETA.* blib   

    # in powershell   
    make realclean 2>$null
    if ($LASTEXITCODE -ne 0) {
        Remove-Item Makefile, MYMETA.* , blib -Recurse -Force
    }

### 3. Run the suite one last time

    perl Makefile.PL
    make test                  # 202 subtests across 8 test files, incl. the 1975-2100 sweep

### 4. Check the manifest

`MANIFEST` lists every file that ships. This `RELEASING.md` is deliberately
excluded via `MANIFEST.SKIP` (maintainer-only file). To regenerate after
adding/removing shipped files:

    make manifest
    git diff MANIFEST          # review, then commit

**Makefile.PL must be listed in MANIFEST.** Older ExtUtils::MakeMaker
versions do not add it automatically, and a tarball without it cannot be
installed (`make disttest` fails with "Can't open perl script Makefile.PL").

### 5. Test exactly what will ship

    make disttest

This builds the dist copy and runs the whole test suite *inside it*, so a
missing file in MANIFEST fails here instead of on a CPAN tester's machine.

### 6. Build the tarball

    make dist
    # -> NepaliDateTime-<version>.tar.gz

Inspect it:

    tar tzf NepaliDateTime-<version>.tar.gz

You should see `Makefile.PL`, `META.yml`, `META.json`, `README.md`,
`LICENSE`, `Changes`, `cpanfile`, `lib/`, `t/`, `examples/demo.pl`.
(No MYMETA.\*, no `.git`, no `RELEASING.md`.)

### 7. Upload to PAUSE

Fast path:

    cpan-upload -u SUMAN NepaliDateTime-<version>.tar.gz

or via the web: log in at <https://pause.perl.org> ->
"Upload a file to CPAN" -> choose the tarball -> Upload.

Notes:

- The filename must be `Distname-VERSION.tar.gz` — `make dist` guarantees it.
- Upload as a **regular (stable) release** (no underscore in the version).
- PAUSE sends an indexer report by email within minutes. "Indexed OK" is
  what you want. If it mentions permission problems on a package name,
  resolve them from the PAUSE "Change permissions" screen before
  re-uploading the fixed file.

### 8. Verify propagation (10 minutes - 2 hours)

- <https://metacpan.org/dist/NepaliDateTime> shows <version> as latest; the
  release page renders `README.md` — this is the file users see first.
- <https://metacpan.org/pod/NepaliDateTime> renders the POD of
  `lib/NepaliDateTime.pm` (updated synopsis etc.).
- `cpanm NepaliDateTime` installs <version>.
- CPAN Testers reports start arriving over the following days:
  <http://matrix.cpantesters.org/?dist=NepaliDateTime>

### 9. Tag the release

    git tag -a v<version> -m "NepaliDateTime <version>"
    git push origin main --tags

Optionally create a GitHub release from the tag and attach the tarball.

## What users see on MetaCPAN (why README.md matters)

- **Release page** (`metacpan.org/release/SUMAN/NepaliDateTime-<version>`):
  the README is rendered right under the file list. MetaCPAN prefers
  `README.md` and renders it as Markdown — that is why this distribution
  keeps a rich, example-driven `README.md`.
- **Module/pod page** (`metacpan.org/pod/NepaliDateTime`): the POD of the
  main module file, `lib/NepaliDateTime.pm`. The SYNOPSIS there is the
  first code a searcher sees, so keep both in sync.

## Rollback / next version

CPAN uploads are permanent (files can be deleted but never replaced under
the same name). If something is broken, fix it and release the next version
(<upgraded_version>) — never re-upload the same version number.
