# Configures the Point-to-Point Protocol Daemon (pppd) for PPPoE connections.
{
  config,
  lib,
  ...
}:
with lib; let
  cfg = config.nm.pppd;

  # Define the structure for a single PPPoE peer connection
  peerType = types.submodule {
    options = {
      en = mkEnableOption "Enable this specific PPPoE peer configuration.";

      autostart = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to automatically start the PPPoE session on boot.";
      };

      interface = mkOption {
        type = types.str;
        default = "wan";
        description = "The physical interface to use for the PPPoE connection (e.g., 'eth0' or 'wan').";
      };

      username = mkOption {
        type = types.str;
        default = "random";
        description = "The username to use for the PPPoE authentication ('name' option in pppd config).";
      };

      password = mkOption {
        type = types.str;
        default = "random";
        description = "The password to use for the PPPoE authentication.";
      };

      configExtra = mkOption {
        type = types.lines;
        default = ''
          persist
          maxfail 0
          holdoff 5

          noipdefault
          defaultroute
          # replacedefaultroute
          # usepeerdns
        '';
        description = "Extra configuration lines to append to the pppd configuration file.";
      };
    };
  };
in {
  # --- 1. Define Options ---
  options.nm.pppd = {
    en = mkEnableOption "Enable and configure the pppd network service.";

    peers = mkOption {
      type = types.attrsOf peerType;
      default = {};
      example = literalExpression ''
        { edpnet = { username = "user@isp.net"; password = "..."; interface = "eth0"; }; }
      '';
      description = "An attribute set of PPPoE peer configurations.";
    };
  };

  /*
  * When the system starts up pppd-edpnet.service, you should now see a ppp0 interface
    with an IP address (note: if you already have a default gateway set on the system
    when the PPPoE seesion comes online, it will not replace the degault gateway).

  # Example usage
  ```nix
   nm.pppd = {
    en = true;

    peers = {
      # This peer replicates your original 'edpnet' configuration
      edpnet = {
        en = true;
        username = "your_actual_username"; # Update this
        password = "your_actual_password"; # Update this
        interface = "enp4s0";

        # All default configExtra lines are used unless you explicitly override them
      };

      # Example of a second, more minimalist peer
      test_session = {
        en = false; # Disabled by default
        autostart = false;
        username = "testuser";
        password = "testpassword";
        interface = "eth1";
        configExtra = ''
          defaultroute
        '';
      };
    };
  };
  ````
  */

  # --- 2. Define Configuration ---
  config = mkIf cfg.en {
    # Main pppd service enment
    services.pppd.enable = true;

    # Map the modular peers configuration to the upstream service.pppd.peers structure
    services.pppd.peers =
      mapAttrs
      (name: peer: {
        # Pass through the standard options
        enable = peer.en;
        autostart = peer.autostart;

        # Construct the final pppd configuration file content
        config = ''
          plugin  pppoe.so ${peer.interface}

          name "${peer.username}"
          password "${peer.password}"

          ${peer.configExtra}
        '';
      })
      # Only process peers that are explicitly end
      (filterAttrs (name: peer: peer.en) cfg.peers);

    networking.networkmanager.unmanaged = ["enp4s0"];
    networking.interfaces.enp4s0.useDHCP = false;
    networking.nameservers = ["1.1.1.1" "8.8.8.8"];
  };
}
