{ inputs, ... }:
{
  here = { };
  imports = [ inputs.lix.nixosModules.default ];
}
