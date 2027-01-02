# LINDA's Ollama daemons: name -> port. Ports are sequential in name order.
#
# Shared by services/ollama.nix (units) and services/litellm-backends.nix
# (routes), so a route cannot point at the wrong daemon. Each profile in
# linda-ollama-models.nix names its daemon. Keep topology/LINDA.json's wireg0
# firewall list in step; services/ollama.nix asserts it.
{
  cpu = { port = 11434; };
  cuda = { port = 11435; };
  vulkan = { port = 11436; };
}
