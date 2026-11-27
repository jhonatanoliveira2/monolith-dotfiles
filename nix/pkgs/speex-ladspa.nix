# The SpeexDSP preprocessor as a LADSPA plugin (Settings > Microphone > Noise suppression > SpeexDSP): the same
# source the Arch side compiles on request (scripts/micnoise/speex_ladspa.c), into lib/ladspa of the profile.
{
  lib,
  stdenv,
  speexdsp,
}:
stdenv.mkDerivation {
  pname = "monolith-speex-ladspa";
  version = "1";
  dontUnpack = true;
  buildInputs = [ speexdsp ];
  buildPhase = ''
    runHook preBuild
    $CC -O2 -Wall -Werror -fPIC -shared -o libmonolith_speex_ladspa.so ${../../configs/.config/quickshell/scripts/micnoise/speex_ladspa.c} -lspeexdsp -lm
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 libmonolith_speex_ladspa.so $out/lib/ladspa/libmonolith_speex_ladspa.so
    runHook postInstall
  '';
  meta = {
    description = "SpeexDSP noise suppression, AGC and dereverberation as a mono LADSPA plugin";
    license = with lib.licenses; [ mit bsd3 ];
    platforms = lib.platforms.linux;
  };
}
