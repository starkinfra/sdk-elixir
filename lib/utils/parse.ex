defmodule StarkInfra.Utils.Parse do
  alias EllipticCurve.Signature
  alias EllipticCurve.PublicKey
  alias EllipticCurve.Ecdsa
  alias StarkInfra.Utils.Check
  alias StarkInfra.Utils.JSON
  alias StarkInfra.Utils.API
  alias StarkInfra.User.Project
  alias StarkInfra.User.Organization
  alias StarkInfra.ApiClient
  alias StarkInfra.Error
  alias StarkInfra.Utils.Request
  @moduledoc false

  @doc """
  Create a single Event struct received from event listening at subscribed user endpoint.
  If the provided digital signature does not check out with the StarkInfra public key, an "invalidSignature"
  error will be returned.

  ## Parameters (required):
    - `content` [string]: response content from request received at user endpoint (not parsed)
    - `signature` [string]: base-64 digital signature received at response header "digital-signature"

  ## Options:
    - `cache_pid` [PID, default nil]: PID of the process that holds the public key cache, returned on previous parses. If not provided, a new cache process will be generated.
    - `user` [Organization/Project/ApiClient, default nil]: Organization, Project or ApiClient struct returned from StarkInfra.project(). Only necessary if default project or organization has not been set in configs.

  ## Return:
    - Event struct with updated attributes
    - Cache PID that holds the Stark Infra public key in order to avoid unnecessary requests to the API on future parses
  """
  @spec parse_and_verify(
    content: binary,
    signature: binary,
    cache_pid: PID,
    resource_maker: any,
    user: Project.t() | Organization.t() | ApiClient.t()
  ) ::
    {:ok, {Event.t(), binary}} | {:error, [Error.t()]}
  def parse_and_verify(parameters \\ []) do
    parameters =
    Enum.into(
      parameters |> Check.enforced_keys([:content, :signature]),
      %{cache_pid: nil, user: nil}
    )
    parse(parameters.user, parameters.content, parameters.signature, parameters.cache_pid, parameters.resource_maker, parameters.key)
  end

  @doc """
  Same as parse(), but it will unwrap the error tuple and raise in case of errors.
  """
  @spec parse_and_verify!(
    content: binary,
    signature: binary,
    cache_pid: PID,
    resource_maker: any,
    key: binary,
    user: Project.t() | Organization.t() | ApiClient.t()
  ) :: {Event.t(), any}
  def parse_and_verify!(parameters \\ []) do
    case parse_and_verify(parameters) do
      {:ok, {event, cache_pid_}} -> {event, cache_pid_}
      {:error, errors} -> raise API.errors_to_string(errors)
    end
  end

  @doc """
  Verify the authenticity of a content string received from a request listening at the request url,
  without parsing it as JSON.
  If the provided digital signature does not check out with the StarkInfra public key, an "invalidSignature"
  error will be returned.

  ## Parameters (required):
    - `content` [string]: response content from request received at user endpoint (not parsed)
    - `signature` [string]: base-64 digital signature received at response header "digital-signature"

  ## Options:
    - `cache_pid` [PID, default nil]: PID of the process that holds the public key cache, returned on previous parses. If not provided, a new cache process will be generated.
    - `user` [Organization/Project/ApiClient, default nil]: Organization, Project or ApiClient struct returned from StarkInfra.project(). Only necessary if default project or organization has not been set in configs.

  ## Return:
    - verified content string
  """
  @spec verify(
    content: binary,
    signature: binary,
    cache_pid: PID,
    user: Project.t() | Organization.t() | ApiClient.t()
  ) ::
    {:ok, binary} | {:error, [Error.t()]}
  def verify(parameters \\ []) do
    parameters =
    Enum.into(
      parameters |> Check.enforced_keys([:content, :signature]),
      %{cache_pid: nil, user: nil}
    )
    verify_content(parameters.user, parameters.content, parameters.signature, parameters.cache_pid)
  end

  @doc """
  Same as verify(), but it will unwrap the error tuple and raise in case of errors.
  """
  @spec verify!(
    content: binary,
    signature: binary,
    cache_pid: PID,
    user: Project.t() | Organization.t() | ApiClient.t()
  ) :: binary
  def verify!(parameters \\ []) do
    case verify(parameters) do
      {:ok, content} -> content
      {:error, errors} -> raise API.errors_to_string(errors)
    end
  end

  defp verify_content(user, content, signature, cache_pid) when is_nil(cache_pid) do
    # verify never hands the cache back, so it is stopped on success too.
    with_new_cache(fn new_cache_pid ->
      try do
        verify_content(user, content, signature, new_cache_pid)
      after
        stop_cache(new_cache_pid)
      end
    end)
  end

  defp verify_content(user, content, signature, cache_pid) do
    case verify_signature(user, content, signature, cache_pid) do
      {:ok, true} -> {:ok, content}
      {:ok, false} -> {:error, [invalid_signature_error()]}
      {:error, errors} -> {:error, errors}
    end
  end

  defp parse(user, content, signature, cache_pid, resource_maker, key) when is_nil(cache_pid) do
    with_new_cache(fn new_cache_pid -> parse(user, content, signature, new_cache_pid, resource_maker, key) end)
  end

  defp parse(user, content, signature, cache_pid, resource_maker, key) do
    case verify_signature(user, content, signature, cache_pid) do
      {:ok, true} -> {:ok, {content |> parse_content(resource_maker, key), cache_pid}}
      {:ok, false} -> {:error, [invalid_signature_error()]}
      {:error, errors} -> {:error, errors}
    end
  end

  # A new cache nobody owns (error result or exception) is stopped; unlinked first so a trapping caller gets no :EXIT.
  defp with_new_cache(fun) do
    {:ok, cache_pid} = Agent.start_link(fn -> %{} end)

    try do
      fun.(cache_pid) |> stop_cache_on_error(cache_pid)
    catch
      kind, reason ->
        stop_cache(cache_pid)
        :erlang.raise(kind, reason, __STACKTRACE__)
    end
  end

  defp stop_cache_on_error({:error, _errors} = error, cache_pid) do
    stop_cache(cache_pid)
    error
  end

  defp stop_cache_on_error(result, _cache_pid), do: result

  defp stop_cache(cache_pid) do
    Process.unlink(cache_pid)

    # A dead Agent must not hide the original exception with a :noproc exit.
    try do
      Agent.stop(cache_pid)
    catch
      :exit, _reason -> :ok
    end
  end

  defp parse_content(content, resource_maker, key) when is_nil(key) do
    API.from_api_json(
      JSON.decode!(content),
      resource_maker
    )
  end

  defp parse_content(content, resource_maker, key) do
    API.from_api_json(
      JSON.decode!(content)[key],
      resource_maker
    )
  end

  defp invalid_signature_error() do
    %Error{
      code: "invalidSignature",
      message: "The provided signature and content do not match the Stark Infra public key"
    }
  end

  # A missing signature is refused like a malformed one, before any request.
  defp verify_signature(user, content, signature_base_64, cache_pid) do
    case parse_signature(signature_base_64) do
      {:ok, signature} -> verify_with_keys(user, content, signature, cache_pid)
      :error -> {:error, [%Error{code: "invalidSignature", message: "The provided signature is not valid"}]}
    end
  end

  defp verify_with_keys(user, content, signature, cache_pid) do
    case cached_key_valid?(content, signature, cache_pid) do
      true -> {:ok, true}
      false -> verify_with_listed_keys(user, content, signature, cache_pid)
    end
  end

  defp cached_key_valid?(content, signature, cache_pid) do
    case get_public_key(cache_pid) do
      nil -> false
      pem -> signature_valid?(content, signature, pem)
    end
  end

  defp verify_with_listed_keys(user, content, signature, cache_pid) do
    case fetch_public_keys(user, cache_pid) do
      {:ok, public_keys} -> {:ok, Enum.any?(public_keys, &signature_valid?(content, signature, &1))}
      {:error, errors} -> {:error, errors}
    end
  end

  defp signature_valid?(content, signature, pem) do
    case parse_public_key(pem) do
      {:ok, public_key} -> Ecdsa.verify?(content, signature, public_key)
      :error -> false
    end
  end

  defp usable_public_key?(pem) do
    parse_public_key(pem) != :error
  end

  # starkbank_ecdsa signals malformed DER with a throw or one of these exceptions, depending on the bytes.
  defp parse_signature(base_64) do
    {:ok, Signature.fromBase64!(base_64)}
  rescue
    _error in [RuntimeError, ArgumentError, FunctionClauseError, MatchError, CaseClauseError, SystemLimitError] ->
      :error
  catch
    :throw, _reason -> :error
  end

  # Same failures as parse_signature/1. P-256 keys are readable but never verify a Stark signature: unusable.
  defp parse_public_key(pem) do
    case PublicKey.fromPem!(pem) do
      %{curve: %{name: :secp256k1}} = public_key -> {:ok, public_key}
      _other_curve -> :error
    end
  rescue
    _error in [RuntimeError, ArgumentError, FunctionClauseError, MatchError, CaseClauseError, SystemLimitError] ->
      :error
  catch
    :throw, _reason -> :error
  end

  # Only the first usable key is cached and a list without one empties the cache, so an older key is trusted
  # only while /public-key lists it. A failed request keeps the cache.
  defp fetch_public_keys(user, cache_pid) do
    case Request.fetch(:get, "public-key", query: %{limit: 10}, user: user) do
      {:ok, response} -> response |> extract_public_keys(cache_pid)
      {:error, errors} -> {:error, errors}
    end
  end

  defp extract_public_keys(response, cache_pid) do
    case Jason.decode(response) do
      {:ok, %{"publicKeys" => listed}} when is_list(listed) ->
        public_keys = Enum.map(listed, &public_key_content/1)
        update_public_key(cache_pid, Enum.find(public_keys, &usable_public_key?/1))
        {:ok, public_keys}

      _unexpected ->
        {:error,
         [
           %Error{
             code: "unknownError",
             message: "Unexpected response from /public-key"
           }
         ]}
    end
  end

  defp public_key_content(%{"content" => content}), do: content

  defp public_key_content(_item), do: nil

  defp get_public_key(cache_pid) do
    Agent.get(cache_pid, fn map -> Map.get(map, :StarkInfra_public_key) end)
  end

  defp update_public_key(cache_pid, public_key) do
    Agent.update(cache_pid, fn map -> Map.put(map, :StarkInfra_public_key, public_key) end)
    cache_pid
  end
end
