{ greet }:
{
  testNobody = {
    expr = greet [ ];
    expected = "Hello!";
  };
  testOne = {
    expr = greet [ "Ada" ];
    expected = "Hello, Ada!";
  };
  testTwo = {
    expr = greet [
      "Ada"
      "Bob"
    ];
    expected = "Hello, Ada and Bob!";
  };
  testThree = {
    expr = greet [
      "Ada"
      "Bob"
      "Cy"
    ];
    expected = "Hello, Ada, Bob and Cy!";
  };
}
