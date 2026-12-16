{ pkgs, ... }:
{
  # Keep CUDA scoped to the PyTorch family. The global cudaSupport switch also
  # enables unrelated packages such as TensorRT, whose Jetson-only libcudla
  # dependency is not buildable on x86_64.
  nixpkgs.config.cudaCapabilities = [ "8.9" ];
  nixpkgs.overlays = [
    (_final: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (pythonFinal: pythonPrev: {
          torch = pythonPrev.torch.override { cudaSupport = true; };
          torchvision = pythonPrev.torchvision.override {
            torch = pythonFinal.torch;
          };
          torchaudio = pythonPrev.torchaudio.override {
            cudaSupport = true;
            torch = pythonFinal.torch;
          };
        })
      ];
    })
  ];

  hardware = {
    graphics.enable = true;
    nvidia.open = true;
  };
  services.xserver.videoDrivers = [ "nvidia" ];
  environment.systemPackages = [ pkgs.nvtop ];
}
