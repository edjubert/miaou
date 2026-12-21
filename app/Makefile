APP_NAME = Miaou
APP_BUNDLE = $(APP_NAME).app
APP_DIR = $(HOME)/Applications
# Empty means build-app.py builds the CLI from this checkout. An explicit
# CLI_BIN still permits bundling a separately built release artifact.
CLI_BIN ?=

# Package.swift enumerates sources; cached manifests can omit newly added files.
.PHONY: build dev app install-app install-only icon clean test

build:
	swift build --manifest-cache none -c release

# Debug build whose season can be pinned through the preferences:
# make dev && defaults write com.edjubert.Miaou seasonDevOverride halloween
dev:
	swift build --manifest-cache none -Xswiftc -DSEASON_DEV

icon:
	mkdir -p .build
	swiftc scripts/icon/main.swift Sources/Miaou/MistralLogo.swift Sources/Miaou/PetGlyph.swift Sources/Miaou/SantaHat.swift Sources/Miaou/Chaton.swift Sources/Miaou/Chonk.swift Sources/Miaou/Nemochonk.swift Sources/Miaou/Decoration.swift Sources/Miaou/Umbrella.swift Sources/Miaou/FlowerCrown.swift Sources/Miaou/Sunglasses.swift -o .build/icongen
	.build/icongen Resources/AppIcon.icns

app:
	CLI_BIN="$(CLI_BIN)" python3 build-app.py

install-only:
	INSTALL_DIR="$(APP_DIR)" python3 build-app.py --install-only

install-app: app install-only

test:
	swift test --manifest-cache none
	python3 -m unittest discover -s scripts/tests

clean:
	swift package clean
	rm -rf $(APP_BUNDLE)
