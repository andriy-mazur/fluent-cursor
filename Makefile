.PHONY: build test run check poll probe setup list calibrate
build: .build/fluent-cursor

.build/fluent-cursor: Sources/FluentCursor/main.swift Sources/FluentCursor/Layout.swift Sources/FluentCursor/Setup.swift Sources/FluentCursor/Calibration.swift Sources/FluentCursor/Profiles.swift Sources/FluentCursor/MouseAccess.swift Sources/FluentCursor/Wizard.swift Sources/FluentCursor/Menu.swift Sources/FluentCursor/MenuIcon.swift Sources/FluentCursor/DisplayMap.swift
	mkdir -p .build
	swiftc -O $^ -o $@

test:
	mkdir -p .build
	swiftc Sources/FluentCursor/Layout.swift Sources/FluentCursor/Setup.swift Sources/FluentCursor/Calibration.swift Sources/FluentCursor/Profiles.swift Sources/FluentCursor/MouseAccess.swift Tests/FluentCursorTests/LayoutTests.swift -o .build/layout-tests
	.build/layout-tests

check: build
	.build/fluent-cursor check $(ARGS)

run: build
	.build/fluent-cursor run $(ARGS)

probe: build
	.build/fluent-cursor run $(ARGS) --probe

poll: build
	.build/fluent-cursor run $(ARGS) --poll

setup: build
	.build/fluent-cursor setup $(ARGS)

list: build
	.build/fluent-cursor list

calibrate: build
	.build/fluent-cursor calibrate $(ARGS)

.PHONY: menu install-menu
menu: build
	.build/fluent-cursor menu $(ARGS)

install-menu: app
	./install-menu.sh $(ARGS)

.PHONY: app release
app: build
	bash Scripts/package.sh native

release: test
	bash Scripts/package.sh universal
