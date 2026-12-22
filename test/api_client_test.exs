defmodule StarkInfraTest.ApiClient do
  use ExUnit.Case

  alias StarkInfra.ApiClient

  @users [:project, :organization, :api_client]

  defmodule Http do
    def request(_method, {_url, headers}, _http_options, _options) do
      send(self(), {:headers, headers})
      {:ok, {{'HTTP/1.1', 200, 'OK'}, [], '{"cursor": null, "publicKeys": []}'}}
    end
  end

  setup do
    {private_key, _public_key} = StarkInfra.Key.create()
    %{credentials: [environment: :sandbox, id: "123", private_key: private_key]}
  end

  @tag :api_client
  test "access_id without workspace_id", %{credentials: credentials} do
    assert %ApiClient{access_id: "api-client/123"} = StarkInfra.api_client(credentials)
    assert %ApiClient{access_id: "api-client/123"} = StarkInfra.api_client(credentials ++ [workspace_id: nil])
    assert %ApiClient{access_id: "api-client/123"} = StarkInfra.api_client(credentials ++ [workspace_id: ""])
  end

  @tag :api_client
  test "access_id with workspace_id", %{credentials: credentials} do
    assert %ApiClient{access_id: "api-client/123/workspace/456"} = StarkInfra.api_client(credentials ++ [workspace_id: "456"])
  end

  @tag :api_client
  test "replace returns an ApiClient with the new workspace_id and keeps the original", %{credentials: credentials} do
    api_client = StarkInfra.api_client(credentials ++ [workspace_id: "456"])
    replaced = ApiClient.replace(api_client, "789")

    assert replaced == %ApiClient{
      environment: api_client.environment,
      id: api_client.id,
      access_id: "api-client/123/workspace/789",
      private_key: api_client.private_key,
      workspace_id: "789"
    }
    assert %ApiClient{access_id: "api-client/123/workspace/456", workspace_id: "456"} = api_client
    assert ApiClient.replace(api_client, "").access_id == "api-client/123"
  end

  @tag :api_client
  test "api_client raises when a required parameter is missing", %{credentials: credentials} do
    for key <- [:environment, :id, :private_key] do
      assert_raise RuntimeError, "the following parameters are missing: #{key}", fn ->
        StarkInfra.api_client(Keyword.delete(credentials, key))
      end
    end
  end

  @tag :api_client
  test "api_client is accepted as the user of a request", %{credentials: credentials} do
    replace_http()

    assert sent_access_id(user: StarkInfra.api_client(credentials)) == "api-client/123"
    assert sent_access_id(user: StarkInfra.api_client(credentials ++ [workspace_id: "456"])) == "api-client/123/workspace/456"
  end

  @tag :api_client
  test "api_client is accepted as the default user", %{credentials: credentials} do
    replace_http()
    set_default_users(api_client: credentials)

    assert sent_access_id() == "api-client/123"
  end

  @tag :api_client
  test "project and organization keep precedence as the default user", %{credentials: credentials} do
    replace_http()

    set_default_users(project: credentials, organization: credentials, api_client: credentials)
    assert sent_access_id() == "project/123"

    set_default_users(organization: credentials, api_client: credentials)
    assert sent_access_id() == "organization/123"

    set_default_users(api_client: credentials)
    assert sent_access_id() == "api-client/123"
  end

  @tag :api_client
  test "raises when there is no default user", %{credentials: credentials} do
    replace_http()

    set_default_users(api_client: credentials)
    assert sent_access_id() == "api-client/123"

    set_default_users([])
    assert_raise RuntimeError, "no default user was located in configs and no user was passed in the request", fn ->
      StarkInfra.PublicKey.page(limit: 1)
    end
  end

  @tag :api_client
  test "the sandbox api_client only reads the environment when it is called", %{credentials: credentials} do
    restore_env_on_exit(["SANDBOX_API_CLIENT_ID", "SANDBOX_API_CLIENT_PRIVATE_KEY"])
    ignore_module_conflict()
    System.delete_env("SANDBOX_API_CLIENT_ID")
    System.delete_env("SANDBOX_API_CLIENT_PRIVATE_KEY")

    assert [{StarkInfraTest.Utils.ApiClient, _bytecode}] = Code.compile_file("test/utils/api_client.exs")

    System.put_env("SANDBOX_API_CLIENT_ID", credentials[:id])
    System.put_env("SANDBOX_API_CLIENT_PRIVATE_KEY", credentials[:private_key])
    assert StarkInfraTest.Utils.ApiClient.api_client() == StarkInfra.api_client(credentials)
  end

  @tag :api_client_sandbox
  test "get pix balance with an api_client" do
    {:ok, pix_balance} = StarkInfra.PixBalance.get(user: StarkInfraTest.Utils.ApiClient.api_client())

    assert !is_nil(pix_balance.id)
  end

  # Only the HTTP call is replaced; the user resolution and the request headers run for real.
  defp replace_http() do
    ignore_module_conflict()
    on_exit(fn -> Code.compile_file("lib/utils/request.ex") end)

    source = File.read!("lib/utils/request.ex")
    assert source =~ ":httpc.request("

    source
    |> String.replace(":httpc.request(", "StarkInfraTest.ApiClient.Http.request(")
    |> Code.compile_string()
  end

  # on_exit callbacks run in reverse order, so this one must be registered before those that recompile a module.
  defp ignore_module_conflict() do
    Code.compiler_options(ignore_module_conflict: true)
    on_exit(fn -> Code.compiler_options(ignore_module_conflict: false) end)
  end

  defp set_default_users(users) do
    original = Enum.map(@users, &{&1, Application.fetch_env(:starkinfra, &1)})
    on_exit(fn -> Enum.each(original, &restore_default_user/1) end)

    Enum.each(@users, &Application.delete_env(:starkinfra, &1))
    Enum.each(users, fn {key, credentials} -> Application.put_env(:starkinfra, key, credentials) end)
  end

  defp restore_default_user({key, {:ok, credentials}}), do: Application.put_env(:starkinfra, key, credentials)
  defp restore_default_user({key, :error}), do: Application.delete_env(:starkinfra, key)

  defp restore_env_on_exit(names) do
    original = Enum.map(names, &{&1, System.get_env(&1)})
    on_exit(fn -> Enum.each(original, &restore_env/1) end)
  end

  defp restore_env({name, nil}), do: System.delete_env(name)
  defp restore_env({name, value}), do: System.put_env(name, value)

  defp sent_access_id(options \\ []) do
    assert {:ok, {nil, []}} = StarkInfra.PublicKey.page([limit: 1] ++ options)
    assert_received {:headers, headers}

    {'Access-Id', access_id} = List.keyfind(headers, 'Access-Id', 0)
    to_string(access_id)
  end
end
