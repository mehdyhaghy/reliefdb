# My favorites: facilities and networks a signed-in user starred (bug bash 261019-005).
class FavoritesController < ApplicationController
  def index
    @title = t("favorites.index.heading")
    ids = current_user.favorites.group(:favoritable_type).pluck(:favoritable_type, Arel.sql("ARRAY_AGG(favoritable_id)")).to_h
    @facilities = Shelter.where(id: ids["Shelter"]).order(Arel.sql("upper(name)")).to_a
    @networks = Campaign.networks.visible_to(current_user).where(id: ids["Campaign"]).order(Arel.sql("LOWER(name)")).to_a
  end

  def create
    current_user.favorites.find_or_create_by!(favoritable: record)
    redirect_back_or_to favorites_path, notice: t("favorites.added")
  end

  def destroy
    current_user.favorites.where(favoritable: record).delete_all
    redirect_back_or_to favorites_path, notice: t("favorites.removed")
  end

  private

  # Any signed-in user keeps favorites; visitors are sent to sign in.
  def authorize?(_user) = true

  def record
    params[:kind] == "network" ? Campaign.networks.visible_to(current_user).find_by!(slug: params[:id].to_s) : Shelter.find(params[:id])
  end
end
