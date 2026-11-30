{ inputs, ... }:
let
  lib = import ../hosts/_lib.nix { inherit inputs; };
in
{
  flake.nixosConfigurations = {
    amoeba = import ../hosts/amoeba.nix { inherit lib; };
    odin3iso = import ../hosts/odin3iso.nix { inherit lib; };
    chimp = import ../hosts/chimp.nix { inherit lib; };
    dog = import ../hosts/dog.nix { inherit lib; };
    guineapig = import ../hosts/guineapig.nix {
      inherit lib;
      inherit (inputs) disko;
    };
    kitten = import ../hosts/kitten.nix { inherit lib; };
    hare = import ../hosts/hare.nix { inherit lib; };
    hound = import ../hosts/hound.nix { inherit lib; };
    indentbox = import ../hosts/indentbox.nix { inherit lib; };
    sloth = import ../hosts/sloth.nix { inherit lib; };
    monkey = import ../hosts/monkey.nix { inherit lib; };
  };

  flake.darwinConfigurations = {
    cobra = import ../hosts/cobra.nix { inherit lib; };
    crab = import ../hosts/crab.nix { inherit lib; };
  };
}
