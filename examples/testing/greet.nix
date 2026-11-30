{ lib }:
{
  # [ "Ada" "Bob" "Cy" ] -> "Hello, Ada, Bob and Cy!"
  greet =
    names:
    if names == [ ] then
      "Hello!"
    else
      let
        last = lib.last names;
        rest = lib.init names;
      in
      if rest == [ ] then "Hello, ${last}!" else "Hello, ${lib.concatStringsSep ", " rest} and ${last}!";
}
