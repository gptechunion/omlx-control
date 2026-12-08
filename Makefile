# Native, dependency-free Apple Silicon build. No install or service setup.
.DEFAULT_GOAL := build

APP := build/oMLX Control.app
BIN := $(APP)/Contents/MacOS/OMLXControl
APP_SOURCES := Sources/Control.swift Sources/MenuApp.swift Sources/SystemLoad.swift Sources/Localization.swift
SWIFTC := xcrun --sdk macosx swiftc -target arm64-apple-macosx13.0 -swift-version 5 -parse-as-library -module-cache-path build/module-cache
# Read-only source for `make stage-update`; nothing under it is ever written.
INSTALLED ?= $(HOME)/Applications/oMLX Control.app
STAGE := build/stage/oMLX Control.app

# $(call CHECK_BUNDLE,app): plist lints, and CFBundleLocalizations matches the bundled lproj set exactly.
define CHECK_BUNDLE
app="$(1)"; plist="$$app/Contents/Info.plist"; \
/usr/bin/plutil -lint "$$plist" && \
langs=$$(/usr/bin/plutil -extract CFBundleLocalizations json -o - "$$plist" | tr -d '[]"' | tr ',' ' ') && \
test -n "$$langs" && \
for l in $$langs; do /usr/bin/plutil -lint "$$app/Contents/Resources/$$l.lproj/Localizable.strings" >/dev/null || { echo "missing or invalid $$l.lproj" >&2; exit 1; }; done && \
for d in "$$app"/Contents/Resources/*.lproj; do l=$$(basename "$$d" .lproj); case " $$langs " in *" $$l "*) ;; *) echo "unlisted $$d" >&2; exit 1;; esac; done && \
echo "bundle localizations OK:$$langs"
endef

.PHONY: build test verify smoke stage-update help
build:
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"
	/usr/bin/plutil -lint Sources/Info.plist
	for f in Sources/Resources/*.lproj/Localizable.strings; do /usr/bin/plutil -lint "$$f" >/dev/null || exit 1; done
	cp Sources/Info.plist "$(APP)/Contents/Info.plist"
	rm -rf "$(APP)/Contents/Resources/"*.lproj
	cp -R Sources/Resources/*.lproj "$(APP)/Contents/Resources/"
	$(SWIFTC) -O $(APP_SOURCES) -o "$(BIN)"
	/usr/bin/codesign --force --sign - "$(APP)"

build/tests/control: Sources/Control.swift Sources/Localization.swift Tests/Tests.swift Makefile
	mkdir -p build/tests
	$(SWIFTC) Sources/Control.swift Sources/Localization.swift Tests/Tests.swift -o "$@"

build/tests/system: Sources/SystemLoad.swift Sources/Localization.swift Tests/SystemTests.swift Makefile
	mkdir -p build/tests
	$(SWIFTC) Sources/SystemLoad.swift Sources/Localization.swift Tests/SystemTests.swift -o "$@"

build/tests/l10n: Sources/Localization.swift Tests/LocalizationTests.swift Makefile
	mkdir -p build/tests
	$(SWIFTC) Sources/Localization.swift Tests/LocalizationTests.swift -o "$@"

test: build/tests/control build/tests/system build/tests/l10n
	./build/tests/control
	./build/tests/system
	./build/tests/l10n

verify: build
	@$(call CHECK_BUNDLE,$(APP))
	/usr/bin/codesign --verify --strict "$(APP)"

# -Key value pairs are UserDefaults' volatile argument domain: they override without persisting.
smoke: verify
	"$(BIN)" --language
	"$(BIN)" --system-status
	out=$$("$(BIN)" --system-status -OMLXControlLanguage de -AppleLanguages '(fr)'); echo "$$out"; \
	  echo "$$out" | grep -q '^Speicherdruck: ' && ! echo "$$out" | grep -Eq 'metric\.|value\.|%@'
	"$(BIN)" --language -OMLXControlLanguage zh-Hant | grep -qx 'zh-Hant	zh-Hant	繁體中文'
	"$(BIN)" --language -OMLXControlLanguage system -AppleLanguages '(pt-BR, de)' | grep -qx 'system	pt	Português'
	"$(BIN)" --language -OMLXControlLanguage system -AppleLanguages '(ar, hi)' | grep -qx 'system	en	English'
	@echo 'smoke: CLI language checks passed'

# Builds an update of an existing installed bundle under build/stage without touching the original:
# keeps its icon resources and CFBundleIconFile, replaces the executable, Info.plist and lproj catalogues.
stage-update: build
	test -d "$(INSTALLED)/Contents"
	rm -rf build/stage && mkdir -p build/stage
	/usr/bin/ditto "$(INSTALLED)" "$(STAGE)"
	/usr/bin/xattr -cr "$(STAGE)"
	rm -rf "$(STAGE)/Contents/_CodeSignature" "$(STAGE)/Contents/Resources/"*.lproj
	mkdir -p "$(STAGE)/Contents/Resources"
	cp "$(BIN)" "$(STAGE)/Contents/MacOS/OMLXControl"
	cp -R Sources/Resources/*.lproj "$(STAGE)/Contents/Resources/"
	cp Sources/Info.plist "$(STAGE)/Contents/Info.plist"
	for key in CFBundleIconFile CFBundleIconName; do \
	  v=$$(/usr/bin/plutil -extract $$key raw -o - "$(INSTALLED)/Contents/Info.plist" 2>/dev/null) || continue; \
	  /usr/bin/plutil -replace $$key -string "$$v" "$(STAGE)/Contents/Info.plist"; done
	if icon=$$(/usr/bin/plutil -extract CFBundleIconFile raw -o - "$(STAGE)/Contents/Info.plist" 2>/dev/null); then \
	  test -f "$(STAGE)/Contents/Resources/$$icon" || test -f "$(STAGE)/Contents/Resources/$$icon.icns"; fi
	/usr/bin/codesign --force --sign - "$(STAGE)"
	@$(call CHECK_BUNDLE,$(STAGE))
	/usr/bin/codesign --verify --strict "$(STAGE)"
	/usr/bin/codesign -dv "$(STAGE)" 2>&1 | grep -E '^(Identifier|Info.plist entries|Sealed Resources)'
	"$(STAGE)/Contents/MacOS/OMLXControl" --language

help:
	@printf '%s\n' \
	  'Apple Silicon; deployment target macOS 13.0; tested with Swift 6.4.2 on macOS 27.0.1.' \
	  'make / make build  Build and ad-hoc sign build/oMLX Control.app; do not install or launch.' \
	  'make test          Run offline tests; no launchctl or inference requests.' \
	  'make verify        Rebuild, validate the plist, localization resources and signature.' \
	  'make smoke         Verify the bundle, then print local system metrics and CLI language checks (read-only).' \
	  'make stage-update  Copy INSTALLED (default ~/Applications/oMLX Control.app, read-only) to build/stage and update it there.' \
	  'LaunchAgent setup is separate and opt-in; none of these targets modifies services.'
