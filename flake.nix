# Use Lix to eval.
let
  nixConfig = {
    extra-experimental-features = [
      "coerce-integers"
      "flake-self-attrs"
      "flakes"
      "lix-custom-sub-commands"
      "nix-command"
      "pipe-operator"
    ];
    extra-substituters = [
      # "https://mirrors.nju.edu.cn/nix-channels/store"
      "https://cache.nixos.org"
      "https://nix-community.cachix.org"
      "https://noctalia.cachix.org"
      "https://afnix-hydra.s3-bulk-web.afnix.fr/"
      # inputs.agl
      "https://ezkea.cachix.org"
      # inputs.cachyos-kernel
      "https://cache.lantian.pub/lantian"
      # Disabled: returns 502 Bad Gateway (nginx) for /nix-cache-info, which makes
      # substitutes/IFD fail unless `--fallback` is passed. The authoritative
      # verification is the same as CI: `nix flake check --repair --all-systems`
      # (see parts/gh-workflows).
      # "https://cache.xinux.uz"
      "https://lialh4.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "afnix:oqt801y+IwJ09XRtNDQYCKb7zuCw9DQXQk8fDWPkwxM="
      "ezkea.cachix.org-1:ioBmUbJTZIKsHmWWXPe1FSFbeVe+afhfgqgTSNd34eI="
      "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
      # Disabled together with the cache.xinux.uz substituter above.
      # "cache.xinux.uz:BXCrtqejFjWzWEB9YuGB7X2MV4ttBur1N8BkwQRdH+0="
      "lialh4.cachix.org-1:4j2YJj81SVMTyZWnEnMFnQ/I5j2g2IdFinQ8m9dv5c4="
    ];
  };
in
{
  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } (
      { config, ... }: {
        liuxu.fp = {
          nixos = {
            sharedModules = [ config.flake.nixosModules.liuxu ];
            hosts = {
              LiAlH4-Laptop.modules = ./devices/thinkbook-14-g4p-iap;
              LiAlH4-Server.modules = ./devices/asus-h110t;
              # LiAlH4-Onecloud = {
              #   arch = "armv7l-linux";
              #   modules = ./devices/onecloud;
              # };
            };
          };
        };
        flatFlake.config.allowed = [
          # Shouldn't override.
          [
            "cachyos-kernel"
            "nixpkgs"
          ]
          # Not possible to flatten.
          # See: https://github.com/nix-community/nix-on-droid/blob/55b6449b4582a4ba3ce712543c973360a026db7d/flake.nix#L7
          [
            "nix-on-droid"
            "nixpkgs-for-bootstrap"
          ]
        ];
        imports = [
          inputs.flat-flake.flakeModules.flatFlake
          inputs.github-actions-nix.flakeModules.default
          inputs.vaultix.flakeModules.default
          ./parts
        ];
        _module.args.root = ./.;
        systems = import inputs.systems;
        flake = {
          nixConfig = nixConfig;
          vaultix = {
            identity = "/home/lialh4/.config/vaultix/identity.txt";
            cache = "./secrets/cache";
            defaultSecretDirectory = "./secrets";
            # Post-quantum backup recipient for every secret. age refuses to mix
            # post-quantum and classic recipients in one file, so this must stay
            # post-quantum together with the identity.
            extraRecipients = [
              "age1pq12c36vh29hsz6x5cj4jhw9jfufhjuqqgs8xxjxa22w56hzw90lcmuc2nm2avh0q98xfuzlczp8yan9gqsfsdqgndf5j5qm0pyglc4wpw68slhcqj65um0jqnqpxsq4a8u82mesuk2dgav6dqhrrpfxtsh8net5aw2ns8qu92lyauh2g9350sdksyx9ps393ccqrsv2ck5y88xxg2qxdayqs6kkvu5jka54utt8j3uwgfdsym6h9fjv8hrcl6x2yzhf92kmstelpq8kaar04qtsgnjpnz5gyadcfy3d6wjg4j4jjt5fq8z97xdxyn4c658ejekhzmyxpt5339ar8auqavx35mq894rm274fjaqfgfvhvl4r7kew6mrupjs6wvk5zwvl9z5yh2wrxtwh3k5dxy8hzdps5d6xhasyfwlzsxyzq6uwfuul25yk3hsvxspxvtwyfdn47y66yf9ymkh037gyfnl07eej5ntn3ytztl0gevleqr24gdet8vks7944qr6v2e2k4wkw59pw7tmgrx3kawzq6t8zjnsfqwwvkfrwfqmjv0c9qan6a0jxun78r5xchsesqarpza4nxzz8emsyekpvm8vwyaswg6d64mpufu7uhsqqrvfv5qkwn5xdvgxu8yga35uds6fjk8vgqnhv3kt44nwsk9rq4fkpe3skevyx95enduhdjgkk0d9f0kqsfs3afd5ccyfkpzpg84v20cqjzmnyc426jfggf2j36csyy3257ftxxg72fuh62athasp8nmskpx94gs03furr6ft405twt9v0dmjjyda2n9a3u4v0j6mj4masjk47z9ct72l4xmu7kc9x89x8vnxu4nsw8yw9fscu0rnr8lvgtldsxvekyfga77g6rrnscawsz9ym2uns4gw8g4pdxmr4ddfv44yzxllqg6axyak3rjusnr04dkc7drc7edr58kxxg56qswzy7ym6cfgqdkrj0a6n8lq4qfvdfu0gzpkwqmcwaxfkn0x52yr9gus7cc6hdjrl9tqgrezsav259lk79putr9z6m345kxhxcn523syz44jy7nnnnfq540c0wajejv4rwsnc4ygt3cgpf0h5ep5cmf3fdn8pgs22tpxtrjv0nerzuw02tx8qg9d3xasv9a50gw0s79d2a8n456arz4fwka60a5dc0t2u54zfvszw0cv25mv0utzqume8x7ecsds8pn8te4enrg8fv709zzsxephz9yp5adpply5wstd9fhc4cwpda7pu5485llzx0adcy9drsu0d85terlpk8e5dnxzh2x7jfcggymzrzwjq5lj2tx5z4vrqqu5pz6242cnc37e39xlgr8unqsw3pz5tz7cjw4ev66w0fysn4z373f47kcvyxn35v0a93s7xl9y5x6zxpuxgst74phx9ffjdnp08r5ghuqxz9e488ha4fc3fuqkul9pm0mpqtv4v5n9ts2xf8ysmc39pvqhnjxg49nw3dlmty4wkqy2923qy9s2nt84qpv88wfdmg9gfpzyk2xx2hnuw4pzg7f9fpp2kll658uzc968kdag8k3qlz5kz5ezwnsdcly9nxkf3wnxxfsv37t2yyc6xvne3z0drpzkev2sql73x8v9cznvq9mqgmptrpkysl3tpay7rjvzvjttrzz582ntvv66y6hszfxz0qtyl5kd8n263wf3cv0eqv4vug42wjspdfysnxy4e4fenfz8zuxckea5xnunurpts0deyz9sk3v4lqpr83rs4zt85dtsh8p52fekjj6p7kmqk95schv34q2kh92m4lzmucrx8pqxzm5z2yq4488du4cq0uz3s8chh2j3weffcfyg0y476cnls36tty7027402s950jpcqe6geulp56sjf3z77uautpl6hywsxxl5a69twmzs2c0q8atedunklys4"
            ];
          };
        };
        debug = true;
      }
    );
  inherit nixConfig;
  inputs = {
    systems.url = "github:nix-systems/default-linux";
    nix-kdl.url = "github:Lhcfl/nix-kdl";
    nix-tree-modules = {
      url = "github:LiAlH4qwq/nix-tree-modules";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    crane.url = "github:ipetkov/crane";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    preservation.url = "github:nix-community/preservation";
    lix = {
      # Use a git input rather than `main.tar.gz`. A tarball URL carries no
      # revision, so an upstream commit changes the archive while the lock
      # keeps the old narHash, and every evaluation then fails.
      url = "git+https://git.lix.systems/lix-project/lix";
      flake = false;
    };
    lix-module = {
      url = "git+https://git.lix.systems/lix-project/nixos-module";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        lix.follows = "lix";
        flake-utils.follows = "flake-utils";
        flakey-profile.follows = "";
      };
    };
    flake-utils = {
      url = "github:numtide/flake-utils";
      inputs.systems.follows = "systems";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      # It's indeed Nixpkgs.
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sable = {
      url = "github:SableClient/sable-next";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    crychic = {
      url = "github:crychic-dev/crychic";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
      };
    };
    vaultix = {
      # Pinned to PR #71 ("feat: support post-quantum age key") because age
      # 0.13 support is not on `main` yet. Revert to the plain
      # `git+https://github.com/milieuim/vaultix` URL once it merges.
      url = "git+https://github.com/milieuim/vaultix?rev=8dd0c665f2c5ad63da03c546912a16a32eedf713";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        crane.follows = "crane";
        flake-parts.follows = "flake-parts";
        pre-commit-hooks.follows = "pre-commit-hooks";
      };
    };
    pre-commit-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-compat.follows = "";
      };
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia = {
      url = "github:noctalia-dev/noctalia";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia-greeter = {
      url = "github:noctalia-dev/noctalia-greeter";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    xdg-desktop-portal-umbriel = {
      url = "github:noctalia-dev/xdg-desktop-portal-umbriel";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    umbriel = {
      url = "git+https://github.com/noctalia-dev/umbriel";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        xdg-desktop-portal-umbriel.follows = "xdg-desktop-portal-umbriel";
      };
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    github-actions-nix = {
      url = "https://flakehub.com/f/synapdeck/github-actions-nix/*";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
      };
    };
    zen = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
      };
    };
    nixos-onecloud = {
      url = "github:LiAlH4qwq/nixos-onecloud";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
      };
    };
    cachyos-kernel = {
      url = "github:xddxdd/nix-cachyos-kernel/release";
      inputs = {
        # Shouldn't override nixpkgs.
        flake-parts.follows = "flake-parts";
        flake-compat.follows = "";
      };
    };
    peer-ban-helper = {
      # url = "/mnt/data/lialh4/Projects/peer-ban-helper-nix";
      url = "github:lialh4qwq/peer-ban-helper-nix";
      inputs = {
        systems.follows = "systems";
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
      };
    };
    agl = {
      url = "github:ezKEa/aagl-gtk-on-nix/release-26.11";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        rust-overlay.follows = "rust-overlay";
        flake-compat.follows = "";
      };
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        crane.follows = "crane";
        rust-overlay.follows = "rust-overlay";
        # It not used, so set it to empty.
        # See: https://github.com/nix-community/lanzaboote/blob/4eda91dd5abd2157a2c7bfb33142fc64da668b0a/flake.nix#L7
        pre-commit.follows = "";
      };
    };
    tg-transient = {
      url = "github:lialh4qwq/tg-transient";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        systems.follows = "systems";
        flake-parts.follows = "flake-parts";
        treefmt-nix.follows = "treefmt-nix";
        github-actions-nix.follows = "github-actions-nix";
      };
    };
    nix-on-droid = {
      url = "github:nix-community/nix-on-droid";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        # Absolutely `Nixpkgs`.
        # See: https://github.com/nix-community/nix-on-droid/blob/55b6449b4582a4ba3ce712543c973360a026db7d/flake.nix#L23
        nixpkgs-docs.follows = "nixpkgs";
        home-manager.follows = "home-manager";
        # Tested, null-ok.
        nmd.follows = "";
        # Tested, null-ok.
        nix-formatter-pack.follows = "";
      };
    };
    flat-flake = {
      url = "github:linyinfeng/flat-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    libpam-pwdfile-rs = {
      url = "github:lialh4qwq/libpam-pwdfile-rs";
      # url = "path:/mnt/data/lialh4/Projects/libpam-pwdfile-rs";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
      };
    };
    opencode-sanitizer = {
      url = "github:lialh4qwq/opencode-sanitizer";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
      };
    };
    pe-key-scanner = {
      url = "github:lialh4qwq/pe-key-scanner";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
      };
    };
    hoyofall = {
      url = "github:lialh4qwq/hoyofall";
      # url = "path:/mnt/data/lialh4/Projects/hoyofall";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
      };
    };
  };
}
