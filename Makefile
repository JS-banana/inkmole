APP := .build/AmberKeeperValidation.app/Contents
SWIFT := xcrun swiftc -swift-version 6 -target $(shell uname -m)-apple-macosx15.4 -parse-as-library -default-isolation MainActor -warnings-as-errors

.PHONY: verify build
verify: build
	bash Validation/run.sh

build:
	mkdir -p $(APP)/MacOS $(APP)/Resources
	rustc --edition=2024 -D warnings Validation/Origin/main.rs -o .build/amberkeeper-origin
	$(SWIFT) $(SWIFT_FLAGS) Validation/WebKit/*.swift App/Browser/Site.swift App/Compare/Rehearsal.swift -o $(APP)/MacOS/AmberKeeperValidation
	cp Validation/WebKit/Info.plist $(APP)/
	cp -R Validation/WebKit/Extension $(APP)/Resources/
	codesign --force --sign - .build/AmberKeeperValidation.app
	codesign --verify --strict .build/AmberKeeperValidation.app

CORE := $(wildcard App/Library/*.swift App/Browser/*.swift App/Compare/*.swift)
MAC := $(CORE) $(wildcard App/*.swift App/UI/*.swift)
BROWSER_ASSETS := $(wildcard App/Browser/*.js) App/Browser/Rules.json
MAC_APP := .build/AmberKeeperDev.app
PREVIEW := .build/AmberKeeperPreview.app
TEST := .build/AmberKeeperTests.app

# Each binary is a separate bundle. Tests and renders never start the website session.
define bundle
	@mkdir -p $(1)/Contents/MacOS $(1)/Contents/Resources
	@cp App/Info.plist $(1)/Contents/
	@plutil -replace CFBundleIdentifier -string "$(3)" $(1)/Contents/Info.plist
	@plutil -replace CFBundleName -string "$(4)" $(1)/Contents/Info.plist
	@cp $(BROWSER_ASSETS) logo.png $(5) $(1)/Contents/Resources/
	$(SWIFT) $(SWIFT_FLAGS) $(2) -o $(1)/Contents/MacOS/AmberKeeperDev
	codesign --force --sign - $(1)
	codesign --verify --strict $(1)
endef

.PHONY: test-build test measure-history app-build app preview-build preview snapshots sites-build sites records
test-build:
	$(call bundle,$(TEST),$(CORE) App/Workbench.swift Tests/*.swift,com.amberkeeper.macos.tests,AmberKeeper Tests,Tests/Check.js)

test: test-build
	$(TEST)/Contents/MacOS/AmberKeeperDev

measure-history: SWIFT_FLAGS := -O
measure-history: test-build
	$(TEST)/Contents/MacOS/AmberKeeperDev --measure-history

app-build:
	@if pgrep -f "^$(CURDIR)/$(MAC_APP)/Contents/MacOS/AmberKeeperDev" >/dev/null; then echo '请先退出当前开发版。'; exit 1; fi
	$(call bundle,$(MAC_APP),$(MAC),com.amberkeeper.macos.dev,AmberKeeper Dev)

app: app-build
	open $(MAC_APP)

records: app-build
	open $(MAC_APP) --args --offline

preview-build:
	$(call bundle,$(PREVIEW),-D PREVIEW $(MAC) Preview/*.swift,com.amberkeeper.macos.preview,AmberKeeper Preview)

preview: preview-build
	open $(PREVIEW)

snapshots: preview-build
	$(PREVIEW)/Contents/MacOS/AmberKeeperDev --snapshots .build/Previews

sites-build: test app-build
sites: app
