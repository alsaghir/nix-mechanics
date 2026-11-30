let
  user = {
    name = "Ada";
    greeting = "Hello, ${user.name}";
  };
in
user.greeting
