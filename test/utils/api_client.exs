defmodule StarkInfraTest.Utils.ApiClient do
  def api_client do
    StarkInfra.api_client(
      environment: :sandbox,
      id: System.get_env("SANDBOX_API_CLIENT_ID"),
      private_key: System.get_env("SANDBOX_API_CLIENT_PRIVATE_KEY")
    )
  end
end
