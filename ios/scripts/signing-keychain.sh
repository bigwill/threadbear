# Sourced by the build scripts (appstore-upload.sh, install-phone.sh), from ios/.
#
# A build run outside the desktop session (an agent's, or over ssh) can't sign with the login
# keychain: it stays locked there, and codesign fails with errSecInternalComponent. If there's a
# keychain of its own for signing, holding only the development certificate, unlock it with its
# own password and point codesign at it. Setting it up: ios/README.md, "Signing from the
# background". With none, signing uses the login keychain as before.
SIGN_KC=${SIGN_KC:-$HOME/Library/Keychains/threadbear-signing.keychain-db}
SIGN_KC_PASS=${SIGN_KC_PASS:-$HOME/.config/threadbear/signing-keychain-pass}
signing=()
if [[ -f "$SIGN_KC" && -r "$SIGN_KC_PASS" ]]; then
  if security unlock-keychain -p "$(<"$SIGN_KC_PASS")" "$SIGN_KC"; then
    signing=("OTHER_CODE_SIGN_FLAGS=--keychain $SIGN_KC")
    echo "Signing with the keychain at $SIGN_KC"
  else
    echo "Couldn't unlock $SIGN_KC; signing with the login keychain" >&2
  fi
fi
