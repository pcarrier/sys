{ lib, disko }:
lib.bare {
  name = "guineapig";
  system = "x86_64-linux";
  trusted = true;
  desktop = true;
  hardware = ../hw/guineapig.nix;
  extraModules = [
    disko.nixosModules.disko
    ../feat/docker.nix
    ../feat/yas.nix
    ../feat/zfs.nix
    (
      { config, lib, ... }:
      let
        domain = "guineapig.pcarrier.com";
        certDir = config.security.acme.certs.${domain}.directory;
      in
      {
        networking.domain = "pcarrier.com";
        services.nginx.virtualHosts = lib.mkForce {
          ${domain} = {
            enableACME = true;
            forceSSL = true;
            extraConfig = "ssl_buffer_size 4k;";
            locations."/" = {
              proxyPass = "http://127.0.0.1:3264";
              proxyWebsockets = true;
              extraConfig = ''
                proxy_buffering off;
                proxy_request_buffering off;
                tcp_nodelay on;
              '';
            };
          };
          "pcarrier.biostream.tech" = {
            enableACME = true;
            forceSSL = true;
            locations."~ ^/api/datasets/(upload|[^/]+/file)$" = {
              proxyPass = "http://127.0.0.1:8280";
              # Match the gateway's 1 GiB file limit plus 4 KiB of multipart framing.
              extraConfig = "client_max_body_size 1048580k;";
            };
            locations."/" = {
              proxyPass = "http://127.0.0.1:8280";
              proxyWebsockets = true;
            };
          };
        };

        services.yas = {
          shares = lib.mkForce { };
          edges.pcarrier = {
            trustedProxyIps = [ "127.0.0.1" ];
            webTransport = {
              enable = true;
              addr = "0.0.0.0";
              port = 443;
              publicPort = 443;
              certificateFile = "${certDir}/fullchain.pem";
              keyFile = "${certDir}/key.pem";
              openFirewall = true;
            };
          };
        };

        security.acme.certs.${domain}.reloadServices = [ "yas-server@pcarrier.service" ];
        systemd.services."yas-server@pcarrier" = {
          wants = [ "acme-${domain}.service" ];
          after = [ "acme-${domain}.service" ];
          unitConfig.ConditionPathExists = "/etc/yas.env";
          serviceConfig = {
            AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
            SupplementaryGroups = [ config.security.acme.certs.${domain}.group ];
          };
        };
      }
    )
  ];
} lib.commonInputs
