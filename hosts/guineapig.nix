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
        reportDir = "/src/biostream-tech/v2/progress";
        reportHeaders = ''
          disable_symlinks on;
          add_header Cache-Control "private, no-store" always;
          add_header X-Content-Type-Options "nosniff" always;
          add_header Referrer-Policy "same-origin" always;
          add_header Content-Security-Policy "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; font-src 'self'; img-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'" always;
        '';
        reportConfig = reportHeaders + "auth_request /_delta_session;";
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
            locations."= /delta".return = "308 /delta/$is_args$args";
            locations."= /delta/" = {
              root = reportDir;
              tryFiles = "/index.html =404";
              extraConfig = reportConfig + ''
                error_page 401 = /_delta_entry;
              '';
            };
            locations."~ ^/delta/(report[.]js|review[.](js|css)|fonts/ibm-plex-sans[.]woff2|fonts/ibmplexsans-OFL[.]txt|screenshots/[a-z0-9-]+[.]webp)$" = {
              alias = "${reportDir}/$1";
              extraConfig = reportConfig;
            };
            locations."/delta/".return = 404;
            locations."= /_delta_entry" = {
              root = reportDir;
              tryFiles = "/sign-in.html =404";
              extraConfig = reportHeaders + "internal;";
            };
            locations."= /delta/sign-in.js" = {
              alias = "${reportDir}/sign-in.js";
              extraConfig = reportHeaders;
            };
            locations."= /_delta_session" = {
              proxyPass = "http://127.0.0.1:8281/auth/session";
              extraConfig = ''
                internal;
                proxy_method GET;
                proxy_pass_request_body off;
                proxy_set_header Content-Length "";
              '';
            };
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
