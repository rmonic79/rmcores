#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# This file is part of rm-FMTownsIIMX_MiSTer, free software under the GNU General
# Public License, version 3 or later (see LICENSE).
# Author: Umberto Parisi (rmonic79), 2026
#
# FM Towns core: sets up what the core needs on the MiSTer. Copy this script to
# /media/fat/Scripts and run it once from the Scripts menu.
#
# 1. boot.rom, the system ROM of the FM Towns. It does not ship with the core:
#    put the five ROM files of the machine in the folder of the core (upper or
#    lower case names), and the script joins them in this order
#      FMT_DOS.ROM 512 KB, FMT_DIC.ROM 512 KB, FMT_FNT.ROM 256 KB,
#      FMT_F20.ROM 512 KB, FMT_SYS.ROM 256 KB  = 2 MB
#    The folder of the core is the one the MiSTer main uses (Main_MiSTer
#    file_io.cpp, findPrefixDir): the first that exists of
#      /media/usb0..5/FmTownsIIMX, /media/usb0..5/games/FmTownsIIMX,
#      /media/network/FmTownsIIMX, /media/network/games/FmTownsIIMX,
#      /media/fat/cifs/FmTownsIIMX, /media/fat/cifs/games/FmTownsIIMX,
#      /media/fat/FmTownsIIMX, /media/fat/games/FmTownsIIMX
#    and /media/fat/games/FmTownsIIMX if none does. The ROM files are taken
#    from that folder, or from /media/fat/games/FmTownsIIMX when they are not
#    there. A boot.rom already in the folder is kept as boot.rom.bak.
#
# 2. MiSTer.ini: the core needs the MiSTer main MiSTer_FmTowns, selected by
#    the section [FmTownsIIMX] with main=MiSTer_FmTowns. The section is added
#    at the end of /media/fat/MiSTer.ini only when it is not there yet and
#    /media/fat/MiSTer_FmTowns is installed; MiSTer.ini is copied first to
#    MiSTer.ini.bak_fmtowns_<date>. A section already there is left as it is.
#
# 3. boot1.rom: the CPU microcode is built into the core. The core still loads
#    a boot1.rom it finds, in place of its own microcode, and the one of the
#    previous builds does not work with it: a boot1.rom in the folder is
#    renamed boot1.rom.bak.

# Empty on the MiSTer; a test tree can be given in FMTOWNS_TEST_ROOT.
R="${FMTOWNS_TEST_ROOT:-}"
CORE="FmTownsIIMX"
SD_DIR="$R/media/fat/games/$CORE"
INI="$R/media/fat/MiSTer.ini"
MAIN="$R/media/fat/MiSTer_FmTowns"
REF_MD5="d8f85aded4a6c6c7fd148afe222f8864"
TMP="${TMPDIR:-/tmp}/fmtowns_boot.rom"
FAIL=0

# The folder of the core, in the order of Main_MiSTer's findPrefixDir.
DIR=""
for x in 0 1 2 3 4 5; do
	for d in "$R/media/usb$x/$CORE" "$R/media/usb$x/games/$CORE"; do
		[ -d "$d" ] && { DIR="$d"; break 2; }
	done
done
if [ -z "$DIR" ]; then
	for d in "$R/media/network/$CORE" "$R/media/network/games/$CORE" \
	         "$R/media/fat/cifs/$CORE" "$R/media/fat/cifs/games/$CORE" \
	         "$R/media/fat/$CORE" "$SD_DIR"; do
		[ -d "$d" ] && { DIR="$d"; break; }
	done
fi
if [ -z "$DIR" ]; then
	DIR="$SD_DIR"
	mkdir -p "$DIR" || { echo "cannot create $DIR"; exit 1; }
fi
echo "Folder of the core (the one the MiSTer uses): $DIR"

# The file of that name in folder $1, upper or lower case, if any.
find_in() {
	for f in "$1/$2" "$1/$(echo "$2" | tr 'A-Z' 'a-z')"; do
		[ -f "$f" ] && { echo "$f"; return 0; }
	done
	return 1
}

# How many of the five ROM files are in folder $1.
count_roms() {
	local n=0
	for r in FMT_DOS.ROM FMT_DIC.ROM FMT_FNT.ROM FMT_F20.ROM FMT_SYS.ROM; do
		find_in "$1" "$r" > /dev/null && n=$((n + 1))
	done
	echo $n
}

echo
echo "boot.rom (FM Towns system ROM):"
SRC="$DIR"
if [ "$(count_roms "$DIR")" -eq 0 ] && [ "$DIR" != "$SD_DIR" ] && [ "$(count_roms "$SD_DIR")" -gt 0 ]; then
	SRC="$SD_DIR"
fi
if [ "$(count_roms "$SRC")" -eq 0 ]; then
	if [ -f "$DIR/boot.rom" ]; then
		echo "  the ROM files are not there: boot.rom left as it is"
	else
		echo "  no boot.rom and no ROM files: put FMT_DOS.ROM, FMT_DIC.ROM,"
		echo "  FMT_FNT.ROM, FMT_F20.ROM and FMT_SYS.ROM in $DIR and run this again"
		FAIL=1
	fi
else
	[ "$SRC" != "$DIR" ] && echo "  ROM files taken from $SRC"
	rm -f "$TMP"
	ok=1
	for r in FMT_DOS.ROM:524288 FMT_DIC.ROM:524288 FMT_FNT.ROM:262144 FMT_F20.ROM:524288 FMT_SYS.ROM:262144; do
		n="${r%%:*}"; s="${r##*:}"
		f=$(find_in "$SRC" "$n") || { echo "  $n not found in $SRC"; ok=0; continue; }
		if [ "$(stat -c %s "$f")" -ne "$s" ]; then
			echo "  $f is $(stat -c %s "$f") bytes, not $s"
			ok=0
			continue
		fi
		[ $ok -eq 1 ] && { cat "$f" >> "$TMP" || ok=0; }
	done
	if [ $ok -eq 1 ] && [ "$(stat -c %s "$TMP")" -eq 2097152 ]; then
		if [ -f "$DIR/boot.rom" ]; then
			cp -f "$DIR/boot.rom" "$DIR/boot.rom.bak" && echo "  previous boot.rom kept as boot.rom.bak"
		fi
		if cp -f "$TMP" "$DIR/boot.rom"; then
			m=$(md5sum "$DIR/boot.rom" | cut -d' ' -f1)
			echo "  installed $DIR/boot.rom, MD5 $m"
			if [ "$m" = "$REF_MD5" ]; then
				echo "  it is the FM Towns II MX ROM the core is tested with"
			else
				echo "  NOT the FM Towns II MX ROM the core is tested with ($REF_MD5):"
				echo "  check FMT_DOS.ROM first, the free YSDOS one does not start the"
				echo "  LucasArts adventures"
			fi
		else
			echo "  could not write $DIR/boot.rom"
			FAIL=1
		fi
	else
		echo "  nothing built"
		FAIL=1
	fi
	rm -f "$TMP"
fi

echo
echo "MiSTer.ini (section [$CORE], main=MiSTer_FmTowns):"
if tr -d '\r' < "$INI" 2>/dev/null | grep -qi "^[[:space:]]*\[$CORE\][[:space:]]*$"; then
	echo "  the section is already there: MiSTer.ini left as it is"
elif [ ! -f "$MAIN" ]; then
	echo "  $MAIN is not installed: MiSTer.ini left as it is"
	echo "  (install the MiSTer main, then run this again)"
	FAIL=1
elif [ ! -f "$INI" ]; then
	echo "  $INI not found: add these two lines to it yourself"
	echo "    [$CORE]"
	echo "    main=MiSTer_FmTowns"
	FAIL=1
else
	BAK="$INI.bak_fmtowns_$(date +%Y%m%d_%H%M%S)"
	NEW="$INI.new_fmtowns"
	EOL=$'\n'
	[ "$(tr -cd '\r' < "$INI" | head -c 1 | wc -c)" -gt 0 ] && EOL=$'\r\n'
	PRE=""
	[ -s "$INI" ] && [ "$(tail -c 1 "$INI" | od -An -tx1 | tr -d ' \n')" != "0a" ] && PRE="$EOL"
	if cp -f "$INI" "$BAK" && cp -f "$INI" "$NEW" &&
	   printf '%s%s[%s]%smain=MiSTer_FmTowns%s' "$PRE" "$EOL" "$CORE" "$EOL" "$EOL" >> "$NEW" &&
	   tr -d '\r' < "$NEW" | grep -qi "^\[$CORE\]$" &&
	   mv -f "$NEW" "$INI"; then
		sync
		echo "  section added at the end; the previous MiSTer.ini is $BAK"
		echo "  it takes effect the next time the core is loaded"
	else
		rm -f "$NEW"
		echo "  could not update MiSTer.ini: left as it was"
		FAIL=1
	fi
fi

echo
echo "boot1.rom (CPU microcode):"
if [ -f "$DIR/boot1.rom" ]; then
	if mv -f "$DIR/boot1.rom" "$DIR/boot1.rom.bak"; then
		echo "  no longer needed: the old boot1.rom renamed boot1.rom.bak"
	else
		echo "  could not rename $DIR/boot1.rom: delete it, the core does not start with it"
		FAIL=1
	fi
else
	echo "  not needed: the microcode is built into the core"
fi

exit $FAIL
