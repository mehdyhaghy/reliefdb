# Archived facilities and items: hidden from the site until an admin brings them back
# online or moves them to the trash. The trash is deleted for good after 30 days
# (TrashPurgeJob), or at once with "Delete now". Admin only (not listed in the permission table).
module Admin
  class ArchiveController < ApplicationController
    MODELS = { "shelters" => Shelter, "items" => Item }.freeze
    TABS = %w[archive trash].freeze
    PER_PAGE = 50

    def index
      @title = I18n.t("admin.archive.index.title")
      @tab = TABS.include?(params[:tab]) ? params[:tab] : "archive"
      @query = params[:q].to_s.strip.first(100)
      @counts = { "archive" => Shelter.archived.count + Item.archived.count, "trash" => Shelter.trashed.count + Item.trashed.count }
      scope = @tab == "trash" ? :trashed : :archived
      @shelter_total, @shelter_page, @shelter_pages, @shelters = page_of(search(Shelter.public_send(scope)), :facility_page)
      @item_total, @item_page, @item_pages, @items = page_of(search(Item.public_send(scope)), :item_page)
      @shelter_counts = Condition.where(shelter_id: @shelters.map(&:id)).group(:shelter_id).count
      @item_counts = Condition.where(item_id: @items.map(&:id)).group(:item_id).count
    end

    def bring_online
      record = MODELS.fetch(params[:kind]).archived.find(params[:id])
      record.bring_online!(current_user)
      redirect_to admin_archive_path(return_pages), notice: I18n.t("admin.flash.archive_online", name: record.name)
    end

    def trash
      record = MODELS.fetch(params[:kind]).archived.find(params[:id])
      record.trash!(current_user)
      redirect_to admin_archive_path(return_pages),
                  notice: I18n.t("admin.flash.archive_trashed", name: record.name, date: I18n.l(record.deletes_on, format: :grid))
    end

    # Back to the archive.
    def restore
      record = trashed_record
      record.restore_from_trash!(current_user)
      redirect_to admin_archive_path(return_pages), notice: I18n.t("admin.flash.archive_restored", name: record.name)
    end

    # "Delete now": deletes a trashed record with its needs and availability for good.
    def destroy
      record = trashed_record
      record.purge!(current_user)
      redirect_to admin_archive_path(return_pages), notice: I18n.t("admin.flash.archive_deleted", name: record.name)
    end

    private

    # Name or ID match.
    def search(scope)
      return scope if @query.blank?
      return scope.where(id: @query.delete("#").to_i) if @query.match?(/\A#?\d+\z/)
      scope.where(scope.arel_table[:name].matches("%#{scope.sanitize_sql_like(@query)}%"))
    end

    # [total, page, pages, records] for one list, most recently archived or trashed first.
    def page_of(scope, param)
      total = scope.count
      pages = [ (total / PER_PAGE.to_f).ceil, 1 ].max
      page = params[param].to_i.clamp(1, pages)
      order = @tab == "trash" ? { trashed_at: :desc, name: :asc } : { archived_at: :desc, name: :asc }
      records = scope.includes(:archived_by, :trashed_by).order(order).offset((page - 1) * PER_PAGE).limit(PER_PAGE).to_a
      [ total, page, pages, records ]
    end

    def return_pages
      params.permit(:tab, :facility_page, :item_page, :q).to_h.compact_blank
    end

    def trashed_record
      MODELS.fetch(params[:kind]).trashed.find(params[:id])
    end
  end
end
