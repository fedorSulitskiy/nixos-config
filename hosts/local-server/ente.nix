{pkgs, ...}: let
  composeCommand = "${pkgs.docker-compose}/bin/docker-compose --project-name ente --file /etc/ente/compose.yaml --env-file /var/lib/ente/ente.env";
in {
  virtualisation.docker.enable = true;

  environment.systemPackages = [pkgs.docker-compose];
  environment.etc."ente/compose.yaml".source = ./ente/compose.yaml;

  networking.firewall.allowedTCPPorts = [8080 3000 3002 3200];

  systemd.services.ente = {
    description = "Ente Photos Compose project";
    wantedBy = ["multi-user.target"];
    after = ["docker.service" "network-online.target"];
    requires = ["docker.service" "network-online.target"];
    unitConfig.RequiresMountsFor = "/srv/ente-storage";
    path = [pkgs.coreutils pkgs.util-linux];

    preStart = ''
      set -euo pipefail
      umask 077

      state_dir=/var/lib/ente
      storage_dir=/srv/ente-storage
      env_file=$state_dir/ente.env
      museum_file=$state_dir/museum.yaml

      install -d -o root -g root -m 0700 "$state_dir"
      # Never create data on the root filesystem if the dedicated drive is absent.
      mountpoint -q "$storage_dir"
      install -d -o root -g root -m 0700 "$storage_dir"
      # Existing bind ownership must survive restarts: postgres initializes its
      # directory itself, and the current pgsty/silo image runs as root.
      mkdir -p "$state_dir/data" "$state_dir/postgres"
      mkdir -p "$storage_dir/minio" "$storage_dir/originals" "$storage_dir/backups"

      if [[ -f "$env_file" && -f "$museum_file" ]]; then
        exit 0
      fi
      if [[ -e "$env_file" || -L "$env_file" || -e "$museum_file" || -L "$museum_file" ]]; then
        printf '%s\n' 'Ente configuration must contain both ente.env and museum.yaml; refusing to regenerate.' >&2
        exit 1
      fi

      # Keep the official quickstart credential sizes and encoding pipelines.
      gen_user_suffix () { head -c 6 /dev/urandom | base64 | tr -d '\n'; }
      gen_password () { head -c 21 /dev/urandom | base64 | tr -d '\n'; }
      gen_key () { head -c 32 /dev/urandom | base64 | tr -d '\n'; }
      gen_hash () { head -c 64 /dev/urandom | base64 | tr -d '\n'; }
      gen_jwt_secret () { head -c 32 /dev/urandom | base64 | tr -d '\n' | tr '+/' '-_'; }

      pg_pass=$(gen_password)
      minio_user=minio-user-$(gen_user_suffix)
      minio_pass=$(gen_password)
      museum_key=$(gen_key)
      museum_hash=$(gen_hash)
      museum_jwt_secret=$(gen_jwt_secret)

      tmp_dir=$(mktemp -d "$state_dir/.generated.XXXXXX")
      trap 'rm -rf -- "$tmp_dir"' EXIT

      cat >"$tmp_dir/ente.env" <<EOF
      POSTGRES_USER=pguser
      POSTGRES_PASSWORD=$pg_pass
      POSTGRES_DB=ente_db
      MINIO_ROOT_USER=$minio_user
      MINIO_ROOT_PASSWORD=$minio_pass
      ENTE_API_ORIGIN=http://192.168.1.96:8080
      EOF

      cat >"$tmp_dir/museum.yaml" <<EOF
      http:
        use-tls: false

      db:
        host: postgres
        port: 5432
        name: ente_db
        user: pguser
        password: $pg_pass

      s3:
        are_local_buckets: false
        use_path_style_urls: true
        b2-eu-cen:
          key: $minio_user
          secret: $minio_pass
          endpoint: s3.fedor.systems:8443
          region: eu-central-2
          bucket: b2-eu-cen
        wasabi-eu-central-2-v3:
          key: $minio_user
          secret: $minio_pass
          endpoint: s3.fedor.systems:8443
          region: eu-central-2
          bucket: wasabi-eu-central-2-v3
          compliance: false
        scw-eu-fr-v3:
          key: $minio_user
          secret: $minio_pass
          endpoint: s3.fedor.systems:8443
          region: eu-central-2
          bucket: scw-eu-fr-v3

      apps:
        public-albums: http://192.168.1.96:3002
        embed-albums: http://192.168.1.96:3006
        photobook: http://192.168.1.96:3014
        public-locker: http://192.168.1.96:3005
        public-paste: http://192.168.1.96:3008
        cast: http://192.168.1.96:3004
        accounts: http://192.168.1.96:3001
        public-memories: http://192.168.1.96:3010

      key:
        encryption: $museum_key
        hash: $museum_hash

      jwt:
        secret: $museum_jwt_secret

      internal:
        admins:
          - 1580559962386438
        disable-registration: true
      EOF

      chmod 0600 "$tmp_dir/ente.env" "$tmp_dir/museum.yaml"

      # Publish fully written files only; roll back if the second rename fails.
      mv -T "$tmp_dir/ente.env" "$env_file"
      if ! mv -T "$tmp_dir/museum.yaml" "$museum_file"; then
        rm -f -- "$env_file"
        exit 1
      fi

      trap - EXIT
      rmdir "$tmp_dir"
    '';

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${composeCommand} up -d";
      ExecStop = "${composeCommand} stop";
    };
  };
}
