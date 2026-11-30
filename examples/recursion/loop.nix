let
  user = {
    name = user.greeting;
    greeting = "Hello, ${user.name}";
  };
in
user.greeting
