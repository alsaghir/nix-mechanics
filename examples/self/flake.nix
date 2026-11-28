{
  description = "self: a flake's own outputs";

  outputs =
    { self }:
    {
      name = "Ada";
      greeting = "Hello, ${self.name}!";
      packages.x86_64-linux.default = self.greeting;
    };
}
