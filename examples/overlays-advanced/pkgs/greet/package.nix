{
  writeShellApplication,
  hello,
}:
writeShellApplication {
  name = "greet";
  runtimeInputs = [ hello ];
  text = ''
    hello "$@"
  '';
  meta = {
    description = "Small greeting wrapper";
    mainProgram = "greet";
  };
}
