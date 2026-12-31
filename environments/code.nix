{ config
, lib
, pkgs
, llm-flake
  # , operation
, ...
}:

{
  environment.shellAliases = {
    code = "lite-xl .&";
  };
  environment.systemPackages = with pkgs; [
    # LLM tooling tracks llm-flake via the llm-flake module arg.
    llm-flake.packages.${pkgs.stdenv.hostPlatform.system}.cursor-agent
    llm-flake.packages.${pkgs.stdenv.hostPlatform.system}.grok
    llm-flake.packages.${pkgs.stdenv.hostPlatform.system}.claude-code
    # # operation CLI tracks the operation flake via the operation module arg.
    # operation.packages.${pkgs.stdenv.hostPlatform.system}.op
    pkgs.gpp
    pkgs.git-lfs
    pkgs.entr
    glab
    gh
    #pkgs.emscripten
    #pkgs.pulsar
    #pkgs.upterm
    pkgs.platformio
    #pkgs.cool-retro-term
    pkgs.nix-top
    pkgs.lite-xl
    pkgs.neovim
    pkgs.progress
    pkgs.dnsutils
    pkgs.openssl
    pkgs.terminator
    pkgs.enlightenment.terminology
    pkgs.conky
    pkgs.cmatrix
    pkgs.nms
    pkgs.chafa
    pkgs.lolcat
    pkgs.figlet
    pkgs.cowsay
    pkgs.nmap
    pkgs.tree
    pkgs.ripgrep
    pkgs.bubblewrap
    pkgs.inotify-tools
    pkgs.rsync
    pkgs.git
  ]
  # tmate is marked insecure on nixpkgs_unstable (unpatched since 2022);
  # the refusal lives in outPath evaluation, so probe that depth. Install
  # only where the pin permits evaluation.
  ++ lib.optional (builtins.tryEval pkgs.tmate.outPath).success pkgs.tmate;
}
