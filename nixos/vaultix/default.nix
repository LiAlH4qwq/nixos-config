{
  config,
  inputs,
  lib,
  pkgs,
  root,
  ...
}:
{
  imports = [ inputs.vaultix.nixosModules.default ];

  here = {
    options = {
      hostPubkey = lib.mkOption {
        type = lib.types.nullOr (lib.types.coercedTo lib.types.path builtins.readFile lib.types.str);
        default = null;
        example = lib.literalMD "`./vaultix-host.pub`";
        description = lib.liuxu.mkOsDesc ''
          Public key of this host,
            used by vaultix to re-encrypt secrets for the host.

          Prefer a post-quantum age recipient (`age1pq1...`): the SSH keys that
          older configurations used are quantum-vulnerable, and vaultix now
          warns when it re-encrypts to one. Generate it on the host with
          `age-keygen -pq` and point {option}`hostKeys` at the identity file.
        '';
      };
      hostKeys = lib.mkOption {
        type = lib.types.listOf (
          lib.types.coercedTo lib.types.path (path: {
            inherit path;
            type = "age";
          }) lib.types.attrs
        );
        default = [
          {
            path = "/persist/etc/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
          {
            path = "/persist/var/lib/vaultix/host.key";
            type = "age";
          }
        ];
        description = lib.liuxu.mkOsDesc ''
          Host private keys used by vaultix to decrypt secrets while deploying.

          Defaults to the persisted SSH host key plus a persisted age identity.
          Vaultix selects the key that matches the type of {option}`hostPubkey`
            and ignores the others, so both can be listed at once. Hosts without
            preservation (e.g. the live CD) must override this.
        '';
      };
      localMachine = {
        secrets = lib.mkOption {
          type = with lib.types; attrsOf unspecified;
          default = { };
          description = lib.liuxu.mkOsDesc ''
            Vaultix-native local machine secrets.
              Each key is the vaultix secret id and is mapped to
              `config.vaultix.secrets.<name>`. If `file` is omitted it defaults
              to `secrets/hosts/<hostName>/<name>.age`.
          '';
        };
        templates = lib.mkOption {
          type = with lib.types; attrsOf unspecified;
          default = { };
          description = lib.liuxu.mkOsDesc ''
            Vaultix-native local machine templates,
              mapped directly to `config.vaultix.templates.<name>`.
          '';
        };
        beforeUserborn = lib.mkOption {
          type = with lib.types; listOf str;
          default = [ ];
          description = lib.liuxu.mkOsDesc ''
            Secret/template ids that vaultix must deploy before userborn runs.
          '';
        };
      };
    };

    apply =
      let
        cfg = config.liuxu.nixos.vaultix;
        hostDir = root + "/secrets/hosts/${config.networking.hostName}";
        localSecrets =
          cfg.localMachine.secrets |> lib.mapAttrs (n: v: v // { file = v.file or (hostDir + "/${n}.age"); });
        beforeUserbornFiles =
          config.vaultix.beforeUserborn
          |> lib.filter (id: builtins.hasAttr id config.vaultix.secrets)
          |> map (id: config.vaultix.secrets.${id}.file);
      in
      lib.mkMerge [
        {
          vaultix = {
            settings = lib.mkMerge [
              (lib.mkIf (cfg.hostPubkey != null) { inherit (cfg) hostPubkey; })
              { inherit (cfg) hostKeys; }
            ];
            secrets = localSecrets;
            templates = cfg.localMachine.templates;
            inherit (cfg.localMachine) beforeUserborn;
          };

          environment.systemPackages = with pkgs; [
            age
            ssh-to-age
          ];

          # Home of the post-quantum age host identity used by
          # `liuxu.nixos.vaultix.hostKeys`. The private key itself is generated
          # on the host (`age-keygen -pq`) and never enters the repo.
          systemd.tmpfiles.rules = lib.mkIf config.preservation.enable [
            "d /persist/var/lib/vaultix 0700 root root -"
          ];
        }
        (lib.mkIf config.services.userborn.enable {
          systemd.services.userborn.restartTriggers = beforeUserbornFiles;
        })
      ];
  };
}
