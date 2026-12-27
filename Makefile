APP := .build/AmberKeeperValidation.app/Contents
SWIFT := xcrun swiftc -swift-version 6 -target $(shell uname -m)-apple-macosx15.4 -parse-as-library -default-isolation MainActor -warnings-as-errors

.PHONY: verify build
verify: build
	bash Validation/run.sh

build:
	mkdir -p $(APP)/MacOS $(APP)/Resources
	rustc --edition=2024 -D warnings Validation/Origin/main.rs -o .build/amberkeeper-origin
	$(SWIFT) $(SWIFT_FLAGS) Validation/WebKit/*.swift -o $(APP)/MacOS/AmberKeeperValidation
	cp Validation/WebKit/Info.plist $(APP)/
	cp -R Validation/WebKit/Extension $(APP)/Resources/
	codesign --force --sign - .build/AmberKeeperValidation.app
	codesign --verify --strict .build/AmberKeeperValidation.app

SITES_APP := .build/AmberKeeperDev.app
SITES := $(SITES_APP)/Contents
.PHONY: sites-build sites records
SITES_RUNNING = ps -axww -o comm= | grep -Fx "$(abspath $(SITES))/MacOS/AmberKeeperDev" >/dev/null
sites-build:
	@if $(SITES_RUNNING); then echo "验证窗口正在运行。独立构建请使用 make sites-build SITES_APP=.build/Next/AmberKeeperDev.app"; exit 1; fi
	mkdir -p $(SITES)/MacOS $(SITES)/Resources
	cp Validation/Sites/*.js Validation/Sites/Rules.json $(SITES)/Resources/
	$(SWIFT) $(SWIFT_FLAGS) Validation/Sites/*.swift -o $(SITES)/MacOS/AmberKeeperDev
	cp Validation/Sites/Info.plist $(SITES)/
	codesign --force --sign - $(SITES_APP)
	codesign --verify --strict $(SITES_APP)
	$(SITES)/MacOS/AmberKeeperDev --check

sites:
	@if $(SITES_RUNNING); then \
		echo "复用已打开的验证窗口，保留当前登录态。"; open "$(SITES_APP)"; \
	else \
		$(MAKE) sites-build && open "$(SITES_APP)" --args --rules "$(CURDIR)/Validation/Sites/Rules.json"; \
	fi

records:
	@if $(SITES_RUNNING); then \
		echo "开发版正在运行，可点击本地记录。独立离线回读请先退出开发版。"; \
	else \
		if [ ! -x "$(SITES)/MacOS/AmberKeeperDev" ]; then $(MAKE) sites-build || exit 1; fi; \
		open "$(SITES_APP)" --args --offline; \
	fi
