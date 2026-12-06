QCC ?= qcc
CFLAGS ?= -Wall -Wextra -O2

all: probe-x86_64 probe-static-aarch64.s

probe-x86_64: probe.c
	$(QCC) -Vgcc_ntox86_64 $(CFLAGS) -o $@ probe.c

probe-static-aarch64.s: probe_static.c
	$(QCC) -Vgcc_ntoaarch64le $(CFLAGS) -S -o $@ probe_static.c

clean:
	rm -f probe-x86_64 probe-static-aarch64.s
