{
  lib,
  stdenv,
  makeWrapper,
  runtimeDeps,
}:

let
  brand = import ./brand.nix;
  shareDir = "share/${brand.slug}";
  configDirVar = brand.envPrefix + "CONFIG_DIR";
  # Built with "+" so no shell "$" sits directly in front of a Nix interpolation.
  defaultConfigDir =
    "[ -z \"$" + configDirVar + "\" ] && export " + configDirVar + "=\"$HOME/.config/" + brand.dirName + "\"";
in
stdenv.mkDerivation {
  pname = brand.slug;
  version = "0.2.2";
  src = ./..;

  nativeBuildInputs = [ makeWrapper ];

  phases = [ "installPhase" ];
  installPhase = ''
    mkdir -p $out/${shareDir} $out/bin
    cp -r $src/src $src/shell.qml $out/${shareDir}/
    chmod +x $out/${shareDir}/src/scripts/*.sh 2>/dev/null || true

    install -Dm755 ${./launcher.sh} $out/bin/.${brand.slug}-unwrapped
    substituteInPlace $out/bin/.${brand.slug}-unwrapped --replace-fail "@share@" "$out/${shareDir}"

    makeWrapper $out/bin/.${brand.slug}-unwrapped $out/bin/${brand.slug} \
      --prefix PATH : "${lib.makeBinPath runtimeDeps}" \
      --set ${brand.envPrefix}INSTALL_DIR "$out/${shareDir}" \
      --set ${brand.envPrefix}NIX "1" \
      --run ${lib.escapeShellArg defaultConfigDir}
  '';

  meta = {
    description = "Modular session shell for Hyprland built with Quickshell";
    homepage = brand.repoUrl;
    license = lib.licenses.agpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = brand.slug;
  };
}
