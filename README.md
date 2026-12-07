# Halo Office Desktop Editors

Halo Office Desktop Editors — an open-source office suite tailored for Indonesia.

Halo Office is a free, offline-first desktop office suite that combines text, spreadsheet, presentation, form, PDF, and diagram tools on Windows, Linux, and macOS. It is fully compatible with Office Open XML formats (`.docx`, `.xlsx`, `.pptx`) and OpenDocument formats.

## Features

* **Document Editor** — full-featured word processing
* **Spreadsheet Editor** — formulas, charts, pivot tables, and data analysis
* **Presentation Editor** — slide design, animations, and presenter tools
* **Form Creator** — fillable document and PDF forms
* **PDF Editor** — viewing, annotation, form filling, and editing
* **Diagram Viewer** — viewing `.vsdx` diagrams
* **Digital signatures** — local document signing support
* **Password protection** — document encryption
* **Scalable UI** — light and dark themes

## Localization & Indonesian Fonts

* Interface and spellchecking focused on **English** (`en-US` / `en-GB`) and **Indonesian** (`id-ID` / Bahasa Indonesia)
* Bundled Indonesian open-source fonts (SIL OFL 1.1): **Plus Jakarta Sans**, **Inter**, **Noto Sans Balinese**, **Noto Sans Sundanese**, and **Noto Sans Batak**

## Components

This super-repository combines the following component submodules:

* `desktop-apps` — native desktop frontend (Windows, Linux, macOS)
* `desktop-sdk` — Chromium/CEF-based desktop SDK
* `core` — document conversion and rendering engine
* `sdkjs` — JavaScript editor SDK
* `sdkjs-forms` — form editor SDK
* `web-apps` — editor UI frontend
* `dictionaries` — English and Indonesian spellcheck dictionaries
* `document-templates` — starter templates (`default`, `en-US`, `id-ID`)
* `core-fonts` — bundled open-source fonts

## Build from source

This is a super-repository; check out submodules before building:

```sh
git submodule update --init --recursive
```

See the build guides:

* **[build/](./build/README.md)** — overall build model (shared CMake definition, common editors payload, vcpkg, and caching)
* **[build/windows/](./build/windows/README.md)** — Windows build (`build.ps1`, MSVC + CMake)
* **[build/linux/](./build/linux/README.md)** — Linux build (Docker / `docker buildx bake`)
* **[build/macos/](./build/macos/README.md)** — macOS ARM64 build (`build/macos/build.sh`, native CMake + Xcode)

## License

Copyright (C) 2009-2026 Ascensio System SIA
Copyright (C) 2025-2026 Euro-Office contributors
Copyright (C) 2026 Halo Business

This is a modified version produced by Halo Business (2026-12-05), based on Euro-Office Desktop Editors and the original ONLYOFFICE software developed by Ascensio System SIA. Halo Business is not affiliated with, endorsed by, or sponsored by Ascensio System SIA or Euro-Office. ONLYOFFICE is a trademark of Ascensio System SIA.

Halo Office Desktop Editors is licensed under the GNU Affero General Public License v3.0 (`AGPL-3.0-only`) with the additional terms under its Section 7 in [LICENSE](LICENSE): retention of notices and attribution, modification notices, legal notices in user interfaces, no trademark licence, and CC BY-SA 4.0 for non-code content. Modifications made by Halo Business and upstream contributors are recorded in [MODIFICATIONS.txt](MODIFICATIONS.txt) and in each component submodule.

The complete corresponding source code is available upon request from Halo Business in accordance with AGPL-3.0 and LGPL.
