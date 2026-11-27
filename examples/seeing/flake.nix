{
  description = "One value to look at";

  outputs =
    { self }:
    {
      user = import ./user.nix;
    };
}
