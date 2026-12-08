# callPackage-style, so `.override { buildGoModule = …; }` swaps the Go.
{ lib, buildGoModule }:
buildGoModule (finalAttrs: {
  pname = "qlimaster";
  # No release tags: releases are continuous snapshots of main.
  version = "0-unstable-2026-12-01";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./go.mod
      ./go.sum
      (lib.fileset.fileFilter (f: f.hasExt "go") ./.)
    ];
  };
  # Bump after changing go.sum; `nix build` prints the new hash.
  vendorHash = "sha256-VeHnZUDv8G1b5etplRe+ji6eixO9TOOiNMsKFPf4hDU=";
  ldflags = [
    "-s"
    "-w"
    "-X main.version=${finalAttrs.version}"
  ];
  meta = {
    description = "Keyboard-driven pub-quiz score manager";
    license = lib.licenses.eupl12;
    mainProgram = "qlimaster";
  };
})
