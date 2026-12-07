# Installation depuis la source : make install [PREFIX=/usr/local] [DESTDIR=]
PREFIX ?= /usr/local
BINDIR  = $(DESTDIR)$(PREFIX)/bin
MANDIR  = $(DESTDIR)$(PREFIX)/share/man/man1

.PHONY: install uninstall check
install:
	install -D -m 0755 ft   $(BINDIR)/ft
	install -D -m 0644 ft.1 $(MANDIR)/ft.1

uninstall:
	rm -f $(BINDIR)/ft $(MANDIR)/ft.1

check:
	tests/run.sh
