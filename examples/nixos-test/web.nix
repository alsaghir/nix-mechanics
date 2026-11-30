{
  name = "web";

  nodes = {
    server =
      { pkgs, ... }:
      {
        services.nginx = {
          enable = true;
          virtualHosts.default.root = pkgs.writeTextDir "index.html" "Hello from the server";
        };
        networking.firewall.allowedTCPPorts = [ 80 ];
      };

    client =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.curl ];
      };
  };

  testScript = ''
    start_all()
    server.wait_for_unit("nginx.service")
    server.wait_for_open_port(80)
    page = client.wait_until_succeeds("curl --fail --silent http://server/")
    assert page == "Hello from the server", page
  '';
}
