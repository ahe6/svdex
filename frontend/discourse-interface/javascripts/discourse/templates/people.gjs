import { hash } from "@ember/helper";
import DFilterInput from "discourse/ui-kit/d-filter-input";
import DirectorySearchTrigger from "../components/svdex-directory-search-trigger.gjs";
import PeopleFilters from "../components/svdex-people-filters.gjs";
import PeopleTable from "../components/svdex-people-table.gjs";
import SidebarAction from "../components/svdex-sidebar-action.gjs";
import AddRecord from "../components/svdex-add-record.gjs";
import bodyClass from "discourse/helpers/body-class";
import hideApplicationFooter from "discourse/helpers/hide-application-footer";
import withEventValue from "discourse/helpers/with-event-value";
import DConditionalLoadingSpinner from "discourse/ui-kit/d-conditional-loading-spinner";
import DEmptyState from "discourse/ui-kit/d-empty-state";
import DLoadMore from "discourse/ui-kit/d-load-more";

export default <template>
  {{bodyClass "users-page svdex-people-page"}}
  {{#if @controller.model.canLoadMore}}{{hideApplicationFooter}}{{/if}}
  <section>
    <DLoadMore @action={{@controller.loadMore}} @enabled={{@controller.model.canLoadMore}} @isLoading={{@controller.isLoading}}>
      <div class="container">
        <div class="users-directory directory">
          <h1 class="sr-only">People</h1>
          <div class="directory-controls svdex-filter-bar">
            <span class="svdex-mobile-list-label list-control-toggle-link-trigger" aria-hidden="true">People</span>
            <div class="svdex-filter-bar__actions">
              <SidebarAction @kind="search">
                <DFilterInput
                  @containerClass="filter-name svdex-directory-search"
                  @icons={{hash left="magnifying-glass"}}
                  @value={{@controller.nameInput}}
                  @filterAction={{withEventValue @controller.onUsernameFilterChanged}}
                  class="no-blur"
                  placeholder="Search by name"
                  aria-label="Search by name"
                />
                <DirectorySearchTrigger @controller={{@controller}} />
              </SidebarAction>
              <PeopleFilters @controller={{@controller}} />
              <SidebarAction @kind="create">
                <AddRecord @kind="person" />
              </SidebarAction>
            </div>
          </div>
          <DConditionalLoadingSpinner @condition={{@controller.isLoading}}>
            {{#if @controller.model.content}}
              <PeopleTable @items={{@controller.model.content}} @order={{@controller.order}} @ascending={{@controller.asc}} />
              <DConditionalLoadingSpinner @condition={{@controller.model.loadingMore}} />
            {{else}}
              <DEmptyState @body="No people found." />
            {{/if}}
          </DConditionalLoadingSpinner>
        </div>
      </div>
    </DLoadMore>
  </section>
</template>
