{
  description = "Greetings that fail";

  outputs =
    { self }:
    {
      greetings = import ./greet-all.nix;
    };
}
