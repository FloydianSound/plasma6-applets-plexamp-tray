PREFIX ?= /usr
DESTDIR ?=

PLASMOID_ID := io.github.floydiansound.plexamptray
PLASMOID_DIR := $(DESTDIR)$(PREFIX)/share/plasma/plasmoids/$(PLASMOID_ID)
LIBDIR := $(DESTDIR)$(PREFIX)/lib/plexamp-tray
BINDIR := $(DESTDIR)$(PREFIX)/bin
UNITDIR := $(DESTDIR)$(PREFIX)/lib/systemd/user
ICONDIR := $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps
LICENSEDIR := $(DESTDIR)$(PREFIX)/share/licenses/plasma6-applets-plexamp-tray

.PHONY: install uninstall kdestore-zip check

install:
	install -dm755 "$(PLASMOID_DIR)/contents/config" \
		"$(PLASMOID_DIR)/contents/icons" \
		"$(PLASMOID_DIR)/contents/ui" \
		"$(LIBDIR)" "$(BINDIR)" "$(UNITDIR)" "$(ICONDIR)" "$(LICENSEDIR)"
	install -Dm644 plasmoid/metadata.json "$(PLASMOID_DIR)/metadata.json"
	install -Dm644 plasmoid/contents/config/main.xml "$(PLASMOID_DIR)/contents/config/main.xml"
	install -Dm644 plasmoid/contents/config/config.qml "$(PLASMOID_DIR)/contents/config/config.qml"
	install -Dm644 plasmoid/contents/icons/plexamp-tray.svg "$(PLASMOID_DIR)/contents/icons/plexamp-tray.svg"
	install -Dm644 plasmoid/contents/ui/main.qml "$(PLASMOID_DIR)/contents/ui/main.qml"
	install -Dm644 plasmoid/contents/ui/configGeneral.qml "$(PLASMOID_DIR)/contents/ui/configGeneral.qml"
	install -Dm644 plasmoid/contents/icons/plexamp-tray.svg "$(ICONDIR)/plexamp-tray.svg"
	install -Dm644 src/plexamp-tray-localhost.cjs "$(LIBDIR)/plexamp-tray-localhost.cjs"
	install -Dm755 src/plexamp-tray-daemon.sh "$(BINDIR)/plexamp-tray-daemon"
	install -Dm755 src/plexamp-tray-setup-headless.sh "$(BINDIR)/plexamp-tray-setup-headless"
	install -Dm755 src/plexamp-tray-mpris.py "$(BINDIR)/plexamp-tray-mpris"
	install -Dm644 systemd/plexamp-tray-daemon.service "$(UNITDIR)/plexamp-tray-daemon.service"
	install -Dm644 systemd/plexamp-tray-mpris.service "$(UNITDIR)/plexamp-tray-mpris.service"
	install -Dm644 LICENSE "$(LICENSEDIR)/LICENSE"

uninstall:
	rm -rf "$(PLASMOID_DIR)" "$(LIBDIR)" "$(LICENSEDIR)"
	rm -f "$(BINDIR)/plexamp-tray-daemon" \
		"$(BINDIR)/plexamp-tray-setup-headless" \
		"$(BINDIR)/plexamp-tray-mpris" \
		"$(UNITDIR)/plexamp-tray-daemon.service" \
		"$(UNITDIR)/plexamp-tray-mpris.service" \
		"$(ICONDIR)/plexamp-tray.svg"

kdestore-zip:
	cd plasmoid && zip -r "../$(PLASMOID_ID).plasmoid" metadata.json contents/

check:
	bash -n src/plexamp-tray-daemon.sh src/plexamp-tray-setup-headless.sh
	python3 -m py_compile src/plexamp-tray-mpris.py
	python3 -c "import json; json.load(open('plasmoid/metadata.json'))"
	qmllint plasmoid/contents/ui/main.qml plasmoid/contents/ui/configGeneral.qml plasmoid/contents/config/config.qml
