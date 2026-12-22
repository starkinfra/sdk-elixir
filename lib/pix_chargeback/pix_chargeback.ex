defmodule StarkInfra.PixChargeback do
  alias __MODULE__, as: PixChargeback
  alias StarkInfra.Utils.Rest
  alias StarkInfra.Utils.Check
  alias StarkInfra.User.Project
  alias StarkInfra.User.Organization
  alias StarkInfra.ApiClient
  alias StarkInfra.Error

  @moduledoc """
  Groups PixChargeback related functions
  """

  @doc """
  A Pix chargeback can be created when fraud is detected on a transaction or a system malfunction
  results in an erroneous transaction.
  It notifies another participant of your request to reverse the payment they have received.
  Create PixChargebacks after a corresponding PixInfraction has been completed (or after a system
  malfunction). The other participant must answer within 24 hours of the PixChargeback's status
  changing to "delivered".
  When you initialize a PixChargeback, the entity will not be automatically
  created in the Stark Infra API. The 'create' function sends the objects
  to the Stark Infra API and returns the created struct.

  ## Parameters (required):
    - `:amount` [integer]: amount in cents to be reversed. ex: 11234 (= R$ 112.34)
    - `:reference_id` [string]: end_to_end_id or return_id of the transaction to be reversed. ex: "E20018183202201201450u34sDGd19lz"
    - `:reason` [string]: reason why the reversal was requested. Options: "flaw", "fraud", "subscriptionFlaw" (the API also assigns "reversalChargeback" automatically when a chargeback stems from a closed Pix Infraction, but it cannot be passed on creation).

  ## Parameters (optional):
    - `:description` [string, default nil]: description for the PixChargeback. Required when `:reason` is "flaw".
    - `:tags` [list of strings, default nil]: list of strings for tagging. ex: ["travel", "food"]

  ## Attributes (return-only):
    - `:id` [string]: unique id returned when the PixChargeback is created. ex: "5656565656565656"
    - `:analysis` [string]: analysis that led to the result.
    - `:bacen_id` [string]: central bank's unique UUID that identifies the PixChargeback.
    - `:sender_bank_code` [string]: bank_code of the Pix participant that created the PixChargeback. ex: "20018183"
    - `:receiver_bank_code` [string]: bank_code of the Pix participant that received the PixChargeback. ex: "20018183"
    - `:rejection_reason` [string]: reason for the rejection of the Pix chargeback. Options: "noBalance", "accountClosed", "unableToReverse"
    - `:reversal_reference_id` [string]: return id of the reversal transaction. ex: "D20018183202202030109X3OoBHG74wo".
    - `:result` [string]: result after the analysis of the PixChargeback by the receiving party. Options: "rejected", "accepted", "partiallyAccepted"
    - `:status` [string]: current PixChargeback status. Options: "created", "failed", "delivered", "closed", "canceled".
    - `:flow` [string]: direction of the chargeback. Options: "out" (you requested it), "in" (requested against you).
    - `:dispute_id` [string]: unique id of the Pix dispute associated with the chargeback.
    - `:is_monitoring_required` [boolean]: whether monitoring is required for this chargeback.
    - `:reversal_bank_code`, `:reversal_branch_code`, `:reversal_account_number`, `:reversal_account_type`, `:reversal_tax_id` [string]: account data of the party that received the reversal.
    - `:created` [DateTime]: creation datetime for the PixChargeback. ex: ~U[2020-3-10 10:30:0:0]
    - `:updated` [DateTime]: latest update datetime for the PixChargeback. ex: ~U[2020-3-10 10:30:0:0]
  """
  @enforce_keys [
    :amount,
    :reference_id,
    :reason
  ]
  defstruct [
    :amount,
    :reference_id,
    :reason,
    :description,
    :tags,
    :id,
    :analysis,
    :bacen_id,
    :sender_bank_code,
    :receiver_bank_code,
    :rejection_reason,
    :reversal_reference_id,
    :result,
    :flow,
    :dispute_id,
    :is_monitoring_required,
    :reversal_account_number,
    :reversal_account_type,
    :reversal_bank_code,
    :reversal_branch_code,
    :reversal_tax_id,
    :status,
    :created,
    :updated
  ]

  @type t() :: %__MODULE__{}

  @doc """
  Create a PixChargeback in the Stark Infra API

  ## Parameters (required):
    - `:chargebacks` [list of PixChargeback]: list of PixChargeback structs to be created in the API.

  ## Options:
    - `:user` [Organization/Project/ApiClient, default nil]: Organization, Project or ApiClient struct returned from StarkInfra.project(). Only necessary if default project or organization has not been set in configs.

  ## Return:
    - list of PixChargeback structs with updated attributes
  """
  @spec create(
    chargebacks: [PixChargeback.t() | map()],
    user: Organization.t() | Project.t() | ApiClient.t() | nil
  ) ::
    {:ok, [PixChargeback.t()]} |
    {:error, Error.t()}
  def create(chargebacks, options \\ []) do
    Rest.post(
      resource(),
      chargebacks,
      options
    )
  end

  @doc """
  Same as create(), but it will unwrap the error tuple and raise in case of errors.
  """
  @spec create!(
    chargebacks: [PixChargeback.t() | map()],
    user: Organization.t() | Project.t() | ApiClient.t() | nil
  ) :: any
  def create!(chargebacks, options \\ []) do
    Rest.post!(
      resource(),
      chargebacks,
      options
    )
  end

  @doc """
  Retrieve the PixChargeback struct linked to your Workspace in the Stark Infra API using its id.

  ## Parameters (required):
    - `:id` [string]: struct unique id. ex: "5656565656565656".

  ## Options:
    - `:user` [Organization/Project/ApiClient, default nil]: Organization, Project or ApiClient struct returned from StarkInfra.project(). Only necessary if default project or organization has not been set in configs.

  ## Return:
    - PixChargeback struct that corresponds to the given id.
  """
  @spec get(
    id: binary,
    user: Organization.t() | Project.t() | ApiClient.t() | nil
  ) ::
    {:ok, PixChargeback.t()} |
    {:error, Error.t()}
  def get(id, options \\ []) do
    Rest.get_id(
      resource(),
      id,
      options
    )
  end

  @doc """
  Same as get(), but it will unwrap the error tuple and raise in case of errors.
  """
  @spec get!(
    id: binary,
    user: Organization.t() | Project.t() | ApiClient.t() | nil
  ) :: any
  def get!(id, options \\ []) do
    Rest.get_id!(
      resource(),
      id,
      options
    )
  end

  @doc """
  Receive a stream of PixChargebacks structs previously created in the Stark Infra API

  ## Options:
    - `:limit` [integer, default nil]: maximum number of structs to be retrieved. Unlimited if nil. ex: 35
    - `:after` [Date or string, default nil]: date filter for structs created after a specified date. ex: ~D[2020-03-10]
    - `:before` [Date or string, default nil]: date filter for structs created before a specified date. ex: ~D[2020-03-10]
    - `:status` [list of strings, default nil]: filter for status of retrieved objects. ex: ["created", "failed", "delivered", "closed", "canceled"]
    - `:ids` [list of strings, default nil]: list of ids to filter retrieved objects. ex: ["5656565656565656", "4545454545454545"]
    - `:bacen_id` [string, default nil]: unique transaction id returned from Central Bank. ex: "ccf9bd9c-e99d-999e-bab9-b999ca999f99"
    - `:reference_ids` [list of strings, default nil]: list of end_to_end_ids or return_ids of the reversed transactions to filter retrieved objects. Max = 30. ex: ["E20018183202201201450u34sDjD7334"]
    - `:flow` [string, default nil]: direction of the Pix Chargeback. Options: "in" for received chargebacks, "out" for chargebacks you requested
    - `:tags` [list of strings, default nil]: filter for tags of retrieved objects. ex: ["travel", "food"]
    - `:user` [Organization/Project/ApiClient, default nil]: Organization, Project or ApiClient struct returned from StarkInfra.project(). Only necessary if default project or organization has not been set in configs.

  ## Return:
    - stream of PixChargeback structs with updated attributes
  """
  @spec query(
    limit: integer,
    after: Date.t() | binary,
    before: Date.t() | binary,
    status: [binary],
    ids: [binary],
    bacen_id: binary,
    reference_ids: [binary],
    flow: binary,
    tags: [binary],
    user: Organization.t() | Project.t() | ApiClient.t() | nil
  ) ::
    {:ok, [PixChargeback.t()]} |
    {:error, Error.t()}
  def query(options \\ []) do
    Rest.get_list(
      resource(),
      options
    )
  end

  @doc """
  Same as query(), but it will unwrap the error tuple and raise in case of errors.
  """
  @spec query!(
    limit: integer,
    after: Date.t() | binary,
    before: Date.t() | binary,
    status: [binary],
    ids: [binary],
    bacen_id: binary,
    reference_ids: [binary],
    flow: binary,
    tags: [binary],
    user: Organization.t() | Project.t() | ApiClient.t() | nil
  ) :: any
  def query!(options \\ []) do
    Rest.get_list!(
      resource(),
      options
    )
  end

  @doc """
  Receive a stream of PixChargebacks structs previously created in the Stark Infra API

  ## Options:
    - `:cursor` [string, default nil]: cursor returned on the previous page function call.
    - `:limit` [integer, default 100]: maximum number of structs to be retrieved. Max = 100. ex: 35
    - `:after` [Date or string, default nil]: date filter for structs created after a specified date. ex: ~D[2020-03-10]
    - `:before` [Date or string, default nil]: date filter for structs created before a specified date. ex: ~D[2020-03-10]
    - `:status` [list of strings, default nil]: filter for status of retrieved objects. ex: ["created", "failed", "delivered", "closed", "canceled"]
    - `:ids` [list of strings, default nil]: list of ids to filter retrieved objects. ex: ["5656565656565656", "4545454545454545"]
    - `:bacen_id` [string, default nil]: unique transaction id returned from Central Bank. ex: "ccf9bd9c-e99d-999e-bab9-b999ca999f99"
    - `:reference_ids` [list of strings, default nil]: list of end_to_end_ids or return_ids of the reversed transactions to filter retrieved objects. Max = 30. ex: ["E20018183202201201450u34sDjD7334"]
    - `:flow` [string, default nil]: direction of the Pix Chargeback. Options: "in" for received chargebacks, "out" for chargebacks you requested
    - `:tags` [list of strings, default nil]: filter for tags of retrieved objects. ex: ["travel", "food"]
    - `:user` [Organization/Project/ApiClient, default nil]: Organization, Project or ApiClient struct returned from StarkInfra.project(). Only necessary if default project or organization has not been set in configs.

  ## Return:
    - stream of PixChargeback structs with updated attributes
    - cursor to retrieve the next page of PixChargeback objects
  """
  @spec page(
    cursor: binary,
    limit: integer,
    after: Date.t() | binary,
    before: Date.t() | binary,
    status: [binary],
    ids: [binary],
    bacen_id: binary,
    reference_ids: [binary],
    flow: binary,
    tags: [binary],
    user: Organization.t() | Project.t() | ApiClient.t() | nil
  ) ::
    {:ok, {binary, [PixChargeback.t()]}} |
    {:error, Error.t()}
  def page(options \\ []) do
    Rest.get_page(
      resource(),
      options
    )
  end

  @doc """
  Same as page(), but it will unwrap the error tuple and raise in case of errors.
  """
  @spec page!(
    cursor: binary,
    limit: integer,
    after: Date.t() | binary,
    before: Date.t() | binary,
    status: [binary],
    ids: [binary],
    bacen_id: binary,
    reference_ids: [binary],
    flow: binary,
    tags: [binary],
    user: Organization.t() | Project.t() | ApiClient.t() | nil
  ) :: any
  def page!(options \\ []) do
    Rest.get_page!(
      resource(),
      options
    )
  end

  @doc """
  Respond to a received PixChargeback.

  ## Parameters (required):
    - `:id` [string]: PixChargeback id. ex: '5656565656565656'
    - `:result` [string]: result after the analysis of the PixChargeback. Options: "rejected", "accepted", "partiallyAccepted".

  ## Parameters (conditionally required):
    - `rejection_reason` [string, default nil]: if the PixChargeback's result is "rejected", a reason is required. Options: "other", "noBalance", "accountClosed", "invalidRequest" ("unableToReverse" is not a valid value).
    - `reversal_reference_id` [string, default nil]: return_id of the reversal transaction. ex: "D20018183202201201450u34sDGd19lz"

  ## Parameters (optional):
    - `analysis` [string, default nil]: description of the analysis that led to the result.
    - `:user` [Organization/Project/ApiClient, default nil]: Organization, Project or ApiClient struct returned from StarkInfra.project(). Only necessary if default project or organization has not been set in configs.

  ## Return:
    - PixChargeback with updated attributes
  """
  @spec update(
    binary,
    result: binary,
    rejection_reason: binary,
    reversal_reference_id: binary,
    analysis: binary,
    user: Project.t() | Organization.t() | ApiClient.t()
  ) ::
    {:ok, Workspace.t()} |
    {:error, [%Error{}]}
  def update(id, result, parameters \\ []) do
    parameters = [result: result] ++ parameters
    Rest.patch_id(
      resource(),
      id,
      parameters
    )
  end

  @doc """
  Same as update(), but it will unwrap the error tuple and raise in case of errors.
  """
  @spec update!(
    binary,
    result: binary,
    rejection_reason: binary,
    reversal_reference_id: binary,
    analysis: binary,
    user: Project.t() | Organization.t() | ApiClient.t()
  ) :: any
  def update!(id, result, parameters \\ []) do
    parameters = [result: result] ++ parameters
    Rest.patch_id!(
      resource(),
      id,
      parameters
    )
  end

  @doc """
  Cancel a PixChargeback entity previously created in the Stark Infra API

  ## Parameters (required):
    - `:id` [string]: struct unique id. ex: "5656565656565656"

  ## Options:
    - `:user` [Organization/Project/ApiClient, default nil]: Organization, Project or ApiClient struct returned from StarkInfra.project(). Only necessary if default project or organization has not been set in configs.

  ## Return:
    - canceled PixChargeback struct
  """
  @spec cancel(
    id: binary,
    user: Organization.t() | Project.t() | ApiClient.t() | nil
  ) ::
    {:ok, PixChargeback.t()} |
    {:error, Error.t()}
  def cancel(id, options \\ []) do
    Rest.delete_id(
      resource(),
      id,
      options
    )
  end

  @doc """
  Same as cancel(), but it will unwrap the error tuple and raise in case of errors.
  """
  @spec cancel!(
    id: binary,
    user: Organization.t() | Project.t() | ApiClient.t() | nil
  ) :: any
  def cancel!(id, options \\ []) do
    Rest.delete_id!(
      resource(),
      id,
      options
    )
  end

  @doc false
  def resource() do
    {
      "PixChargeback",
      &resource_maker/1
    }
  end

  @doc false
  def resource_maker(json) do
    %PixChargeback{
      amount: json[:amount],
      reference_id: json[:reference_id],
      reason: json[:reason],
      description: json[:description],
      tags: json[:tags],
      analysis: json[:analysis],
      bacen_id: json[:bacen_id],
      sender_bank_code: json[:sender_bank_code],
      receiver_bank_code: json[:receiver_bank_code],
      rejection_reason: json[:rejection_reason],
      reversal_reference_id: json[:reversal_reference_id],
      id: json[:id],
      result: json[:result],
      flow: json[:flow],
      dispute_id: json[:dispute_id],
      is_monitoring_required: json[:is_monitoring_required],
      reversal_account_number: json[:reversal_account_number],
      reversal_account_type: json[:reversal_account_type],
      reversal_bank_code: json[:reversal_bank_code],
      reversal_branch_code: json[:reversal_branch_code],
      reversal_tax_id: json[:reversal_tax_id],
      status: json[:status],
      created: json[:created] |> Check.datetime(),
      updated: json[:updated] |> Check.datetime(),
    }
  end
end
