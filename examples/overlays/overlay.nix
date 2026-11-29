final: prev: {
  # Replace hello: the changed recipe from "Changing a package".
  hello = prev.hello.overrideAttrs (old: {
    pname = "hello-hi";
    postInstall = (old.postInstall or "") + ''
      ln -s hello $out/bin/hi
    '';
  });

  # Add a package that uses hello: `final` gives the replaced one.
  greet-twice = final.writeShellScriptBin "greet-twice" ''
    ${final.hello}/bin/hi
    ${final.hello}/bin/hi
  '';
}
