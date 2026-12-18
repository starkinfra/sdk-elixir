defmodule StarkInfraTest.WebhookEvent do
  use ExUnit.Case

  @content "{\"event\": {\"attempt\": 0, \"created\": \"2026-12-18T19:57:40.294792+00:00\", \"delivered\": null, \"deliveredTo\": [], \"dependencyId\": null, \"id\": \"5228530168758272\", \"log\": {\"created\": \"2026-12-18T19:57:38.282416+00:00\", \"errors\": [], \"id\": \"6633057161314304\", \"request\": {\"amount\": 10000, \"cashAmount\": 100, \"cashierBankCode\": \"32160637\", \"cashierType\": \"merchant\", \"created\": \"2026-12-18T19:57:38.247288+00:00\", \"description\": \"A Lannister always pays his debts\", \"disputeId\": \"\", \"endToEndId\": \"E321606372025121822467iUGqgo0011\", \"externalId\": \"\", \"fee\": 0, \"flow\": \"in\", \"id\": \"4963650352709632\", \"initiatorTaxId\": \"\", \"method\": \"manual\", \"priority\": \"high\", \"reason\": null, \"receiverAccountNumber\": \"00000\", \"receiverAccountType\": \"checking\", \"receiverBankCode\": \"32160637\", \"receiverBranchCode\": \"0001\", \"receiverKeyId\": \"\", \"receiverName\": \"Arya Stark\", \"receiverTaxId\": \"012.345.678-90\", \"reconciliationId\": \"\", \"requested\": \"\", \"senderAccountNumber\": \"00000\", \"senderAccountType\": \"checking\", \"senderBankCode\": \"32160637\", \"senderBranchCode\": \"0000\", \"senderName\": \"jamie Lannister\", \"senderTaxId\": \"114.126.049-23\", \"status\": \"processing\", \"tags\": [], \"updated\": \"2026-12-18T19:57:38.282444+00:00\"}, \"type\": \"processing\"}, \"nextAttemptTime\": \"2026-12-18T19:57:40.294792+00:00\", \"subscription\": \"pix-request.in\", \"workspaceId\": \"4828094443552768\"}}"
  @signature "MEQCIDtq/CWQ2krbcfXEGtUBxRFXYav7BrfirVKh7QXTQaHkAiByxS/LmHyLFHBDsmbFz+v6qbIZYgSAcCkrU4I/WYZ36g=="
  @bad_signature "MEUCIQDOpo1j+V40DNZK2URL2786UQK/8mDXon9ayEd8U0/l7AIgYXtIZJBTs8zCRR3vmted6Ehz/qfw1GRut/eYyvf1yOk="
  @malformed_signature "something is definitely wrong"

  @tag :event
  test "get, update and delete webhook event" do
    {:ok, query_event} =
      StarkInfra.Event.query(limit: 1)
      |> Enum.take(1)
      |> hd

    {:ok, get_event} = StarkInfra.Event.get(query_event.id)
    {:ok, delivered_event} = StarkInfra.Event.update(get_event.id, is_delivered: true)
    {:ok, delete_event} = StarkInfra.Event.delete(delivered_event.id)
    assert !is_nil(delete_event.id)
  end

  @tag :event
  test "get!, update! and delete! webhook event" do
    query_event =
      StarkInfra.Event.query!(limit: 1, is_delivered: false)
      |> Enum.take(1)
      |> hd

    get_event = StarkInfra.Event.get!(query_event.id)
    assert !get_event.is_delivered
    delivered_event = StarkInfra.Event.update!(get_event.id, is_delivered: true)
    assert delivered_event.is_delivered
    delete_event = StarkInfra.Event.delete!(delivered_event.id)
    assert !is_nil(delete_event.id)
  end

  @tag :event
  test "query and attempt" do
    for event <- StarkInfra.Event.query!(limit: 2, is_delivered: false) |> Enum.take(2) do
      {:ok, query_attempt} =
        StarkInfra.Event.Attempt.query(event_ids: [event.id], limit: 1)
        |> Enum.take(1)
        |> hd
      {:ok, get_attempt} = StarkInfra.Event.Attempt.get(query_attempt.id)
      assert get_attempt.id == query_attempt.id
    end
  end

  @tag :event
  test "query! and attempt!" do
    for event <- StarkInfra.Event.query!(limit: 2, is_delivered: false) |> Enum.take(2) do
      query_attempt =
        StarkInfra.Event.Attempt.query!(event_ids: [event.id], limit: 1)
        |> Enum.take(1)
        |> hd
      get_attempt = StarkInfra.Event.Attempt.get!(query_attempt.id)
      assert get_attempt.id == query_attempt.id
    end
  end

  @tag :event
  test "page event attempt" do
    {:ok, ids} = StarkInfraTest.Utils.Page.get(&StarkInfra.Event.Attempt.page/1, 2, limit: 5)
    assert length(ids) == 10
  end

  @tag :event
  test "page! event attempt" do
    ids = StarkInfraTest.Utils.Page.get!(&StarkInfra.Event.Attempt.page!/1, 2, limit: 5)
    assert length(ids) == 10
  end

  @tag :event
  test "page event" do
    {:ok, ids} = StarkInfraTest.Utils.Page.get(&StarkInfra.Event.page/1, 2, limit: 5)
    assert length(ids) == 10
  end

  @tag :event
  test "page! event" do
    ids = StarkInfraTest.Utils.Page.get!(&StarkInfra.Event.page!/1, 2, limit: 5)
    assert length(ids) == 10
  end

  @tag :event
  test "query webhook event" do
    StarkInfra.Event.query(limit: 5)
    |> Enum.take(5)
    |> (fn list -> assert length(list) <= 5 end).()
  end

  @tag :event
  test "query! webhook event" do
    StarkInfra.Event.query!(limit: 5)
    |> Enum.take(5)
    |> (fn list -> assert length(list) <= 5 end).()
  end

  @tag :event
  test "pix-key-holmes event log is parsed as PixKeyHolmes.Log" do
    # Events are generated only for subscribed webhooks; the url is never reached,
    # the event is read back through the API with the same json the webhook would carry.
    webhook = StarkInfra.Webhook.create!(
      url: "https://sdk-elixir-event-test.invalid/webhook",
      subscriptions: ["pix-key-holmes"]
    )

    try do
      holmes = StarkInfra.PixKeyHolmes.create!([StarkInfraTest.Utils.PixKeyHolmes.generate_example_pix_key_holmes()]) |> hd

      event = wait_for_event("pix-key-holmes", fn log -> log_holmes_id(log) == holmes.id end)

      assert %StarkInfra.PixKeyHolmes.Log{} = event.log
      assert event.log.holmes.id == holmes.id
    after
      StarkInfra.Webhook.delete!(webhook.id)
    end
  end

  @tag :event
  test "parse webhook event" do
    {:ok, {_event, cache_pid_1}} =
      StarkInfra.Event.parse(
        content: @content,
        signature: @signature
      )

    {:ok, {event, cache_pid_2}} =
      StarkInfra.Event.parse(
        content: @content,
        signature: @signature,
        cache_pid: cache_pid_1
      )

    assert Agent.get(cache_pid_1, fn map -> Map.get(map, :StarkInfra_public_key) end) ==
      Agent.get(cache_pid_2, fn map -> Map.get(map, :StarkInfra_public_key) end)

    assert !is_nil(event.log)
  end

  @tag :event
  test "parse! webhook event" do
    {_event, cache_pid_1} =
      StarkInfra.Event.parse!(
        content: @content,
        signature: @signature
      )

    {event, cache_pid_2} =
      StarkInfra.Event.parse!(
        content: @content,
        signature: @signature,
        cache_pid: cache_pid_1
      )

    assert Agent.get(cache_pid_1, fn map -> Map.get(map, :StarkInfra_public_key) end) ==
      Agent.get(cache_pid_2, fn map -> Map.get(map, :StarkInfra_public_key) end)

    assert !is_nil(event.log)
  end

  @tag :event
  test "parse webhook event with invalid signature" do
    {:error, [error]} =
      StarkInfra.Event.parse(
        content: @content,
        signature: @bad_signature
      )

    assert error.code == "invalidSignature"
  end

  @tag :event
  test "parse webhook event with malformed signature" do
    {:error, [error]} =
      StarkInfra.Event.parse(
        content: @content,
        signature: @malformed_signature
      )

    assert error.code == "invalidSignature"
  end

  @tag :event
  test "parse webhook event with missing signature" do
    {:error, [error]} =
      StarkInfra.Event.parse(
        content: @content,
        signature: nil
      )

    assert error.code == "invalidSignature"
  end

  defp wait_for_event(subscription, matches_log, attempts \\ 15) do
    event =
      StarkInfra.Event.query!(after: Date.utc_today(), limit: 100)
      |> Enum.take(100)
      |> Enum.find(fn event -> event.subscription == subscription and matches_log.(event.log) end)

    cond do
      event -> event
      attempts == 0 -> flunk("no #{subscription} event found for the created resource")
      true ->
        Process.sleep(2000)
        wait_for_event(subscription, matches_log, attempts - 1)
    end
  end

  # works for both the parsed struct and the raw map the SDK returned before the fix
  defp log_holmes_id(%{holmes: %{id: id}}), do: id
  defp log_holmes_id(%{"holmes" => %{"id" => id}}), do: id
  defp log_holmes_id(_log), do: nil
end
