defmodule RomToTheComWeb.Layouts do
  @moduledoc """
  Provides the root HTML document and the shared application layout.
  """
  use RomToTheComWeb, :html

  embed_templates "layouts/*"

  attr :flash, :map, required: true
  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <main>
      <div>
        <.flash_group flash={@flash} />
        {render_slot(@inner_block)}
      </div>
    </main>
    """
  end

  @description "Find the perfect rom-com by adjusting the romance vs comedy slider. Browse and discover romantic comedy films ranked by their rom-to-com ratio."

  def description, do: @description

  def canonical_url do
    url_config = RomToTheComWeb.Endpoint.config(:url)
    "https://#{url_config[:host]}/"
  end

  def schema_markup do
    JSON.encode!(%{
      "@context" => "https://schema.org",
      "@type" => "WebSite",
      "name" => "Rom-to-the-Com",
      "description" => @description
    })
  end
end
