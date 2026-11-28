# Android signing

`debug.keystore` — the debug key every build of this project is signed with (alias `androiddebugkey`,
passwords `android`), committed with the owner's approval (2026-11-28) so APKs from any machine / CI install
over each other. It is a DEBUG key: public by design, never use it for a Google Play release (that needs a
private key kept in a GitHub secret).
