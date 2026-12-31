# Provenance of upstream code

## upstream/pears

- Source: https://github.com/Deadly-Signal/pears, commit 931a831d3c7d1d193620462343f97fa2b034a9f9
- Licence: MIT (`upstream/pears/LICENSE`; every file taken has `SPDX-License-Identifier: MIT`)
- Taken: `NSStackView.{h,m}`, `NSMenuItemCell.{h,m}`, pristine. Adapted copies are in `decompiled/src/`.
- No Apple file or data is in these files. pears derives class names, ivar lists and method signatures from the
  Objective-C metadata of macOS 26 AppKit (its own `docs/`); no Apple headers, comments or resources were copied.

What was changed and why is at the top of each adapted file. The rest of pears was not taken: see
`docs/development/APPKIT-SOURCES.md` in the docs repository.
