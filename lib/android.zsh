#
# Android SDK and JDK environment
#
# ANDROID_HOME defaults to the SDK location Android Studio uses on Linux.
# JAVA_HOME, when unset, defaults to the JDK bundled with Android Studio (the
# one Studio's Gradle uses). Override either in ~/.zshlocal.

if [[ -z "$ANDROID_HOME" && -d "$HOME/Android/Sdk" ]]; then
  export ANDROID_HOME="$HOME/Android/Sdk"
fi

if [[ -n "$ANDROID_HOME" ]]; then
  # Deprecated name, still read by some tools
  export ANDROID_SDK_ROOT="$ANDROID_HOME"
  _extend_path "$ANDROID_HOME/cmdline-tools/latest/bin"
  _extend_path "$ANDROID_HOME/emulator"
  # Last, so it comes first: SDK adb wins over an apt-installed /usr/bin/adb
  _extend_path "$ANDROID_HOME/platform-tools"
fi

if [[ -z "$JAVA_HOME" ]]; then
  for _studio in "$ANDROID_STUDIO_DIR" /opt/android-studio "$HOME/android-studio" \
    /usr/local/android-studio /snap/android-studio/current/android-studio \
    /snap/android-studio/current; do
    if [[ -n "$_studio" && -x "$_studio/jbr/bin/java" ]]; then
      export JAVA_HOME="$_studio/jbr"
      break
    fi
  done
  unset _studio
fi
