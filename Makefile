MAC_ARCH := $(shell uname -m)
SWIFT := xcrun swiftc -swift-version 6 -target $(MAC_ARCH)-apple-macosx15.4 -parse-as-library -default-isolation MainActor -warnings-as-errors
CORE := $(wildcard App/Library/*.swift App/Browser/*.swift App/Compare/*.swift App/Brand/*.swift)
MAC := $(CORE) $(wildcard App/*.swift App/UI/*.swift)
BROWSER_ASSETS := $(wildcard App/Browser/*.js) App/Browser/Rules.json
SAMPLE_ASSETS := Preview/Bookshop.html docs/workspace/sample/bookshop.png
ICON := .build/Brand/Inkmole.icns
MAC_APP := .build/Inkmole Dev.app
PREVIEW := .build/Inkmole Preview.app
TEST := .build/Inkmole Tests.app
VERIFY_APP := .build/Inkmole Verify.app

.PHONY: verify build icons
verify: build
	bash Validation/run.sh

icons: $(ICON)
$(ICON): docs/images/identity/mole/paper.png App/Brand/icons.sh
	bash App/Brand/icons.sh "$<" "$@"

build: icons
	bash App/Brand/configure.sh "$(VERIFY_APP)" Verify
	rustc --edition=2024 -D warnings Validation/Origin/main.rs -o .build/inkmole-origin
	$(SWIFT) $(SWIFT_FLAGS) Validation/WebKit/*.swift App/Browser/Site.swift App/Compare/Rehearsal.swift -o "$(VERIFY_APP)/Contents/MacOS/InkmoleVerify"
	cp -R Validation/WebKit/Extension "$(VERIFY_APP)/Contents/Resources/"
	codesign --force --sign - "$(VERIFY_APP)"
	codesign --verify --strict "$(VERIFY_APP)"

# Each binary is a separate bundle. Tests and renders never start the website session.
define bundle
	bash App/Brand/configure.sh "$(1)" $(2)
	@cp $(BROWSER_ASSETS) $(4) "$(1)/Contents/Resources/"
	$(SWIFT) $(SWIFT_FLAGS) $(3) -o "$(1)/Contents/MacOS/Inkmole$(2)"
	codesign --force --sign - "$(1)"
	codesign --verify --strict "$(1)"
endef

.PHONY: test-build test check-brand check-isolation measure-history app-build app preview-build preview preview-reader preview-study preview-small preview-library preview-recap preview-pair preview-first preview-accounts preview-compact preview-long snapshots sites-build sites records
test-build: icons
	$(call bundle,$(TEST),Tests,-D TESTING $(CORE) App/Workbench.swift App/UI/*.swift Preview/LongThread.swift Preview/Bookshop.swift Preview/SearchStudy.swift Tests/*.swift,Tests/Check.js $(SAMPLE_ASSETS))

test: test-build
	"$(TEST)/Contents/MacOS/InkmoleTests"

check-brand: test-build
	"$(TEST)/Contents/MacOS/InkmoleTests" -AppleLanguages '(en)' --check-brand en
	"$(TEST)/Contents/MacOS/InkmoleTests" -AppleLanguages '(zh-Hans)' --check-brand zh-Hans
	"$(TEST)/Contents/MacOS/InkmoleTests" -AppleLanguages '(zh-Hant)' --check-brand zh-Hant

check-isolation: test-build
	"$(TEST)/Contents/MacOS/InkmoleTests" --check-isolation

measure-history: SWIFT_FLAGS := -O
measure-history: test-build
	"$(TEST)/Contents/MacOS/InkmoleTests" --measure-history

# An older bundle can still be running after the repository has moved.
define require-closed
	@running=$$(lsappinfo find bundleID=$(1)) || exit 1; \
	if test -n "$$running"; then echo '$(2)' >&2; exit 1; fi
endef

app-build: icons
ifeq ($(MAC_APP),.build/Review/Inkmole Dev.app)
	@if ps -axo comm= | grep -Fxq "$(CURDIR)/$(MAC_APP)/Contents/MacOS/InkmoleDev"; then echo '请先退出 Review 开发版。'; exit 1; fi
else
	$(call require-closed,com.amberkeeper.macos.dev,已有开发版在运行。请仅编译 Review 包。)
endif
	$(call bundle,$(MAC_APP),Dev,$(MAC))

app: app-build
	$(call require-closed,com.amberkeeper.macos.dev,请先退出当前开发版。)
	open "$(MAC_APP)"

.PHONY: package-dev
package-dev: icons
	bash App/Brand/package-dev.sh

records: app-build
	$(call require-closed,com.amberkeeper.macos.dev,请先退出当前开发版。)
	open "$(MAC_APP)" --args --offline

preview-build: icons
	$(call require-closed,com.amberkeeper.macos.preview,请先退出当前预览版。)
	$(call bundle,$(PREVIEW),Preview,-D PREVIEW $(MAC) Preview/*.swift,$(SAMPLE_ASSETS))

# CHECK_WINDOW=1 runs a finite, in-process check of the mounted sample and exits.
define open-preview
	$(if $(filter 1,$(CHECK_WINDOW)),"$(PREVIEW)/Contents/MacOS/InkmolePreview" --check-window $(1),open "$(PREVIEW)" $(if $(1),--args $(1)))
endef

preview: preview-build
	$(call open-preview)

preview-study: preview-build
	$(call open-preview,--study)

preview-reader: preview-build
	$(call open-preview,--reader)

preview-first: preview-build
	$(call open-preview,--first-use)

preview-library: preview-build
	$(call open-preview,--library)

preview-recap: preview-build
	$(call open-preview,--recap)

preview-pair: preview-build
	$(call open-preview,--pair)

preview-small: preview-build
	$(call open-preview,--compact)

preview-accounts: preview-build
	$(call open-preview,--accounts)

preview-compact: preview-build
	$(call open-preview,--compact --compare)

preview-long: preview-build
	$(call open-preview,--compact --long-thread)

snapshots: preview-build
	"$(PREVIEW)/Contents/MacOS/InkmolePreview" -AppleLanguages '(zh-Hans)' --snapshots .build/Previews

sites-build: test app-build
sites: app

# Inspect the four already-built channels, including an alternate MAC_APP if in use.
.PHONY: check-bundles
check-bundles:
	bash Tests/CheckBundles.sh "$(MAC_APP)" "$(PREVIEW)" "$(TEST)" "$(VERIFY_APP)"

.PHONY: measure-workspace
WORKSPACE_SECONDS ?= 15
WORKSPACE_RUNS ?= 1
measure-workspace: SWIFT_FLAGS := -O
measure-workspace: preview-build
	/usr/bin/python3 Validation/Workspace/measure.py "$(PREVIEW)/Contents/MacOS/InkmolePreview" $(WORKSPACE_SECONDS) $(WORKSPACE_RUNS)

.PHONY: check-residence
RESIDENCE_SECONDS ?= 120
check-residence: SWIFT_FLAGS := -O
check-residence: test-build
	"$(TEST)/Contents/MacOS/InkmoleTests" --check-residence $(RESIDENCE_SECONDS)
