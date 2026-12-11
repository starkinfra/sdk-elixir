defmodule StarkInfraTest.PublicKeys do
  use ExUnit.Case

  alias EllipticCurve.Ecdsa
  alias EllipticCurve.PrivateKey
  alias EllipticCurve.PublicKey
  alias EllipticCurve.Signature
  alias EllipticCurve.Utils.Der

  @content "{\"event\": {\"log\": {\"transfer\": {\"status\": \"processing\", \"id\": \"5107489032896512\", \"amount\": 2}, \"errors\": [], \"type\": \"sending\", \"id\": \"5648419829841920\", \"created\": \"2020-04-03T13:20:33.164373+00:00\"}, \"subscription\": \"transfer\", \"id\": \"6234355449987072\", \"created\": \"2020-04-03T13:20:40.784479+00:00\"}}"

  @bad_pem "-----BEGIN PUBLIC KEY-----\nAAAA\n-----END PUBLIC KEY-----\n"
  @wrong_structure_pem "-----BEGIN PUBLIC KEY-----\nAgEB\n-----END PUBLIC KEY-----\n"
  @p256_pem "-----BEGIN PUBLIC KEY-----\nMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE3ckGOvd0a8cuRm+iG5RJpkF5bl0L\nb3KwEqp8LYEnjvgFfJEZcGGvUMbmuWQ2lc8J2fjaQ9ESZwi0ZU6rx6fCVg==\n-----END PUBLIC KEY-----\n"
  @p384_pem "-----BEGIN PUBLIC KEY-----\nMHYwEAYHKoZIzj0CAQYFK4EEACIDYgAEO4ODXEJ5og2PZGo3ADhrcTSvRSa7XieE\n6QWz+6RE68yHpyQbiB9GpmhCIxX1sVqXq3gUwtNo2JfwHFlj6WgNMu6CUgilYpLP\nupX66uX1wuvycHHxPTmRmI2JMoRJ5V+N\n-----END PUBLIC KEY-----\n"
  # secp256k1 key whose point is not on the curve (last byte of Y changed).
  @off_curve_pem "-----BEGIN PUBLIC KEY-----\nMFYwEAYHKoZIzj0CAQYFK4EEAAoDQgAE9gTWmNeN3to3r3ifcoun2eTCRLIwBS4C\nGOtgWCt+rPo59GNO/mG9Fu1y6hjC9MEOMCKvJzfr8BT/5kv/V6W/TQ==\n-----END PUBLIC KEY-----\n"
  @match_error_pem "-----BEGIN PUBLIC KEY-----\nMIA=\n-----END PUBLIC KEY-----\n"
  @rsa_pem "-----BEGIN PUBLIC KEY-----\nMIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDIZApf1vtM7zbLZLy8qBQ8e4fL\nc4gDXaBxLWp4U1PodRH0RM473ZKexUou1aHNbtwYk0I4R3o04UuEQaLRqaGRD0bo\n3yOnMFxYuJ5ehliCufiIQ/F/6Zm+CyuLmcvf3hS/1tleJ+fAlWAfjpVDYoft4eAB\nMzruz5DCffIqDwlQ1QIDAQAB\n-----END PUBLIC KEY-----\n"

  # Only the outgoing request is replaced; key parsing and signature checks run for real.
  setup do
    Code.compiler_options(ignore_module_conflict: true)

    Code.compile_string(~S"""
    defmodule StarkInfra.Utils.Request do
      def fetch(:get, "public-key", options) do
        Process.put(:public_key_queries, Process.get(:public_key_queries, []) ++ [options[:query]])

        case Application.get_env(:starkinfra, :public_keys_test_response) do
          nil ->
            contents = Enum.map(Application.get_env(:starkinfra, :public_keys_test_served), &if(is_map(&1), do: &1, else: %{"content" => &1}))
            {:ok, StarkInfra.Utils.JSON.encode!(%{"publicKeys" => contents})}

          {:raw, body} -> {:ok, body}
          {:charlist, body} -> {:ok, :binary.bin_to_list(body)}
          {:error, errors} -> {:error, errors}
          :raise -> raise "Houston"
        end
      end
    end
    """)

    on_exit(fn ->
      Application.delete_env(:starkinfra, :public_keys_test_served)
      Application.delete_env(:starkinfra, :public_keys_test_response)
      Code.compile_file("lib/utils/request.ex")
      Code.compiler_options(ignore_module_conflict: false)
    end)

    keys = [PrivateKey.generate(), PrivateKey.generate(), PrivateKey.generate()]
    serve(keys)
    %{keys: keys, pems: Enum.map(keys, &public_pem/1)}
  end

  defp serve(private_keys), do: serve_pems(Enum.map(private_keys, &public_pem/1))
  defp serve_pems(pems), do: Application.put_env(:starkinfra, :public_keys_test_served, pems)
  defp respond_with(response), do: Application.put_env(:starkinfra, :public_keys_test_response, response)
  defp public_pem(private_key), do: private_key |> PrivateKey.getPublicKey() |> PublicKey.toPem()
  defp sign(private_key), do: @content |> Ecdsa.sign(private_key) |> Signature.toBase64()
  defp fetches(), do: length(Process.get(:public_key_queries, []))
  defp verify(signature), do: StarkInfra.Utils.Parse.verify(content: @content, signature: signature)
  defp parse(signature, cache_pid \\ nil), do: StarkInfra.Event.parse(content: @content, signature: signature, cache_pid: cache_pid)
  defp cached_key(cache_pid), do: Agent.get(cache_pid, &Map.get(&1, :StarkInfra_public_key))
  defp http_error(), do: {:error, [%StarkInfra.Error{code: "internalServerError", message: "Houston"}]}

  defp seeded_cache(pem) do
    {:ok, cache_pid} = Agent.start_link(fn -> %{StarkInfra_public_key: pem} end)
    cache_pid
  end

  # Counts live processes the test started, not links: an Agent that is unlinked but never stopped still counts.
  defp agent_pids() do
    Process.list()
    |> Enum.filter(fn pid ->
      case Process.info(pid, :dictionary) do
        {:dictionary, dictionary} -> self() in Keyword.get(dictionary, :"$ancestors", [])
        nil -> false
      end
    end)
    |> MapSet.new()
  end

  # Der.encodeInteger writes a one-byte length, so the 2 MB integer's length is encoded by hand.
  defp giant_integer_signature() do
    integer = :binary.copy(<<0x11>>, 2 * 1024 * 1024)

    Der.encodeSequence([<<2>> <> Der.encodeLength(byte_size(integer)) <> integer, Der.encodeInteger(1)])
    |> Base.encode64()
  end

  defp giant_point_pem() do
    Der.encodeSequence([
      Der.encodeSequence([Der.encodeOid([1, 2, 840, 10045, 2, 1]), Der.encodeOid([1, 3, 132, 0, 10])]),
      Der.encodeBitString(<<4>> <> :binary.copy(<<0x11>>, 2 * 1024 * 1024))
    ])
    |> Der.toPem("PUBLIC KEY")
  end

  # Runtime-dependent: only an OTP that enforces its bignum size limit raises SystemLimitError for the 2 MB
  # integer and the 2 MB point. Without the limit the library parses them, so those two vectors are left out.
  defp raises_system_limit?(fun) do
    fun.()
    false
  rescue
    error -> match?(%SystemLimitError{}, error)
  catch
    :throw, _reason -> false
  end

  defp giant_signatures() do
    signature = giant_integer_signature()
    if raises_system_limit?(fn -> Signature.fromBase64!(signature) end), do: [signature], else: []
  end

  defp giant_pems() do
    pem = giant_point_pem()
    if raises_system_limit?(fn -> PublicKey.fromPem!(pem) end), do: [pem], else: []
  end

  @tag :event
  test "a signature by the second listed key verifies with one fetch of ten keys", %{keys: keys} do
    assert {:ok, {event, _cache_pid}} = parse(sign(Enum.at(keys, 1)))
    assert event.id == "6234355449987072"
    assert Process.get(:public_key_queries) == [%{limit: 10}]
    assert {:ok, @content} = verify(sign(Enum.at(keys, 1)))
  end

  @tag :event
  test "the cached key verifies without a fetch", %{keys: keys} do
    {:ok, {_event, cache_pid}} = parse(sign(Enum.at(keys, 0)))
    {:ok, {_event, ^cache_pid}} = parse(sign(Enum.at(keys, 0)), cache_pid)

    assert fetches() == 1
  end

  @tag :event
  test "a cache miss fetches once and caches only the first usable key", %{keys: keys, pems: pems} do
    serve_pems([@p256_pem, @bad_pem | pems])
    cache_pid = seeded_cache(Enum.at(pems, 2))

    {:ok, {_event, ^cache_pid}} = parse(sign(Enum.at(keys, 1)), cache_pid)

    assert fetches() == 1
    assert cached_key(cache_pid) == Enum.at(pems, 0)
  end

  @tag :event
  test "a key the API stopped listing is rejected once the cache misses", %{keys: keys} do
    older = Enum.at(keys, 1)
    {:ok, {_event, cache_pid}} = parse(sign(older))
    serve([Enum.at(keys, 0)])

    assert {:error, [%StarkInfra.Error{code: "invalidSignature"}]} = parse(sign(older), cache_pid)
  end

  @tag :event
  test "a key that was never listed fetches once and is an invalid signature" do
    assert {:error, [%StarkInfra.Error{code: "invalidSignature"}]} = parse(sign(PrivateKey.generate()))
    assert fetches() == 1
  end

  @tag :event
  test "unreadable and non-secp256k1 keys are skipped", %{keys: keys, pems: pems} do
    for broken <- [@bad_pem, @wrong_structure_pem, @match_error_pem, @p256_pem, @p384_pem, @off_curve_pem, @rsa_pem, "", %{}, %{"content" => 5}] ++
             giant_pems() do
      serve_pems([broken, Enum.at(pems, 0)])

      assert {:ok, {_event, cache_pid}} = parse(sign(Enum.at(keys, 0)))
      assert cached_key(cache_pid) == Enum.at(pems, 0)
    end
  end

  @tag :event
  test "an empty list or one without a usable key discards the cached key", %{keys: keys, pems: pems} do
    for listed <- [[], [@p256_pem, @bad_pem]] do
      serve_pems(listed)
      cache_pid = seeded_cache(Enum.at(pems, 0))

      assert {:error, [%StarkInfra.Error{code: "invalidSignature"}]} = parse(sign(Enum.at(keys, 1)), cache_pid)
      assert cached_key(cache_pid) == nil
    end
  end

  @tag :event
  test "a failed public key request is returned and keeps the cached key", %{keys: keys, pems: pems} do
    cache_pid = seeded_cache(Enum.at(pems, 0))
    respond_with(http_error())

    assert {:error, [%StarkInfra.Error{code: "internalServerError"}]} = parse(sign(Enum.at(keys, 1)), cache_pid)
    assert cached_key(cache_pid) == Enum.at(pems, 0)
    assert fetches() == 1
  end

  @tag :event
  test "a 200 without a list of public keys is a typed error that keeps the cache", %{keys: keys, pems: pems} do
    cache_pid = seeded_cache(Enum.at(pems, 0))

    for body <- ["{}", "{\"publicKeys\": null}", "", "<html>SECRET-MARKER"] do
      respond_with({:raw, body})

      assert {:error, [%StarkInfra.Error{code: "unknownError", message: message}]} = parse(sign(Enum.at(keys, 1)), cache_pid)
      assert message == "Unexpected response from /public-key"
    end

    assert cached_key(cache_pid) == Enum.at(pems, 0)
  end

  # :httpc answers with a charlist when no body_format is given, so production never sees a binary.
  @tag :event
  test "public keys served as a charlist verify a signature", %{keys: keys, pems: pems} do
    respond_with({:charlist, StarkInfra.Utils.JSON.encode!(%{"publicKeys" => [%{"content" => Enum.at(pems, 1)}]})})

    assert {:ok, {_event, _cache_pid}} = parse(sign(Enum.at(keys, 1)))
  end

  @tag :event
  test "a malformed signature is an invalid signature without a request" do
    for signature <- ["AgEB", "MAQwADAA", "MEUCIQ==", "MAYCAQECAQEA", "MIA=", "!!!", "", nil] ++ giant_signatures() do
      assert {:error, [%StarkInfra.Error{code: "invalidSignature"}]} = parse(signature), inspect(signature, printable_limit: 40)
      assert {:error, [%StarkInfra.Error{code: "invalidSignature"}]} = verify(signature), inspect(signature, printable_limit: 40)
    end

    assert fetches() == 0
  end

  @tag :event
  test "a signature with r and s out of range is an invalid signature" do
    signature = Signature.toBase64(%Signature{r: 0, s: 0})

    assert {:error, [%StarkInfra.Error{code: "invalidSignature"}]} = parse(signature)
  end

  @tag :event
  test "a refused or failed verification without cache_pid leaves no Agent and no exit signal", %{keys: keys} do
    Process.flag(:trap_exit, true)
    before = agent_pids()

    parse(sign(PrivateKey.generate()))
    verify("AgEB")
    respond_with(http_error())
    verify(sign(Enum.at(keys, 0)))

    assert agent_pids() == before
    refute_receive {:EXIT, _pid, _reason}, 100
  end

  @tag :event
  test "a successful verification without cache_pid leaves no Agent", %{keys: keys} do
    before = agent_pids()

    assert {:ok, @content} = verify(sign(Enum.at(keys, 0)))

    assert agent_pids() == before
  end

  @tag :event
  test "a verification that raises without cache_pid leaves no Agent", %{keys: keys} do
    before = agent_pids()
    respond_with(:raise)

    assert_raise RuntimeError, "Houston", fn -> verify(sign(Enum.at(keys, 0))) end

    assert agent_pids() == before
  end

  @tag :event
  test "a cache_pid given to verify stays alive after a success and after an error", %{keys: keys, pems: pems} do
    cache_pid = seeded_cache(Enum.at(pems, 0))

    assert {:ok, @content} = StarkInfra.Utils.Parse.verify(content: @content, signature: sign(Enum.at(keys, 0)), cache_pid: cache_pid)
    assert {:error, _errors} = StarkInfra.Utils.Parse.verify(content: @content, signature: "AgEB", cache_pid: cache_pid)

    assert Process.alive?(cache_pid)
  end

  @tag :event
  test "fifty concurrent verifications with a cold cache succeed", %{keys: keys, pems: pems} do
    serve_pems([@bad_pem | pems])
    {:ok, cache_pid} = Agent.start_link(fn -> %{} end)

    results =
      1..50
      |> Enum.map(fn _ -> Task.async(fn -> parse(sign(Enum.at(keys, 1)), cache_pid) end) end)
      |> Enum.map(&Task.await/1)

    assert Enum.all?(results, &match?({:ok, {_event, ^cache_pid}}, &1))
  end
end
