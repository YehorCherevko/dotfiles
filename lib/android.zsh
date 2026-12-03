#
# Android SDK and JDK environment
#
# ANDROID_HOME defaults to the SDK location Android Studio uses:
# ~/Library/Android/sdk on macOS, ~/Android/Sdk on Linux.
# JAVA_HOME, when unset: on macOS an installed JDK (/usr/libexec/java_home,
# e.g. from `brew install --cask zulu@17`), otherwise the JDK bundled with
# Android Studio (the one Studio's Gradle uses). Override in ~/.zshlocal.

if [[ -z "$ANDROID_HOME" ]]; then
  if [[ "$OSTYPE" == darwin* ]]; then
    _sdk="$HOME/Library/Android/sdk"
  else
    _sdk="$HOME/Android/Sdk"
  fi
  [[ -d "$_sdk" ]] && export ANDROID_HOME="$_sdk"
  unset _sdk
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
  if [[ "$OSTYPE" == darwin* ]]; then
    # /usr/libexec/java_home fails (quietly here) when no JDK is installed.
    if _jdk="$(/usr/libexec/java_home 2>/dev/null)" && [[ -n "$_jdk" ]]; then
      export JAVA_HOME="$_jdk"
    else
      for _studio in "$ANDROID_STUDIO_APP" "/Applications/Android Studio.app" \
        "$HOME/Applications/Android Studio.app"; do
        if [[ -n "$_studio" && -x "$_studio/Contents/jbr/Contents/Home/bin/java" ]]; then
          export JAVA_HOME="$_studio/Contents/jbr/Contents/Home"
          break
        fi
      done
    fi
    unset _jdk _studio
  else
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
fi
