import DFilterInput from "discourse/ui-kit/d-filter-input";
import { hash } from "@ember/helper";
import DirectoryTable from "../components/svdex-companies-table.gjs";
import PluginOutlet from "discourse/components/plugin-outlet";
import bodyClass from "discourse/helpers/body-class";
import hideApplicationFooter from "discourse/helpers/hide-application-footer";
import lazyHash from "discourse/helpers/lazy-hash";
import withEventValue from "discourse/helpers/with-event-value";
import ComboBox from "discourse/select-kit/components/combo-box";
import CompanyFilters from "../components/svdex-company-filters.gjs";
import DirectorySearchTrigger from "../components/svdex-directory-search-trigger.gjs";
import SidebarAction from "../components/svdex-sidebar-action.gjs";
import DButton from "discourse/ui-kit/d-button";
import DConditionalLoadingSpinner from "discourse/ui-kit/d-conditional-loading-spinner";
import DEmptyState from "discourse/ui-kit/d-empty-state";
import DLoadMore from "discourse/ui-kit/d-load-more";

import AddRecord from "../components/svdex-add-record.gjs";
import CompanyTabs from "../components/svdex-securities-tabs.gjs";

export default <template>
  {{#if @controller.model.canLoadMore}}
    {{hideApplicationFooter}}
  {{/if}}

  {{bodyClass "users-page svdex-companies-page"}}
  <section>
    <DLoadMore
      @action={{@controller.loadMore}}
      @enabled={{@controller.model.canLoadMore}}
      @isLoading={{@controller.isLoading}}
    >
      <div class="container">
        <div class="users-directory directory">
          <span>
            <PluginOutlet
              @connectorTagName="div"
              @name="users-top"
              @outletArgs={{lazyHash model=@controller.model}}
            />
          </span>
          <h1 class="sr-only">{{if @controller.isFund "Funds" "Companies"}}</h1>
          <div class="directory-controls svdex-filter-bar {{if @controller.screener 'svdex-company-screener-toolbar'}}">
            <div class="svdex-filter-bar__actions">
              <SidebarAction @kind="search">
                <DFilterInput
                  @containerClass="filter-name svdex-directory-search"
                  @icons={{hash left="magnifying-glass"}}
                  @value={{@controller.nameInput}}
                  @filterAction={{withEventValue @controller.onUsernameFilterChanged}}
                  class="no-blur"
                  placeholder={{@controller.searchLabel}}
                  aria-label={{@controller.searchLabel}}
                />
                <DirectorySearchTrigger @controller={{@controller}} />
              </SidebarAction>
              <CompanyFilters @controller={{@controller}} />
              {{#if @controller.showGroupFilter}}
                <ComboBox
                  class="directory-group-selector"
                  @content={{@controller.groupOptions}}
                  @onChange={{@controller.groupChanged}}
                  @options={{hash none="directory.group.all"}}
                  @value={{@controller.group}}
                />
              {{/if}}
              <PluginOutlet
                @name="users-directory-controls"
                @outletArgs={{lazyHash model=@controller.model}}
              />
              <SidebarAction @kind="create">
                <AddRecord @kind={{if @controller.isFund "fund" "company"}} />
              </SidebarAction>
            </div>
            {{#if @controller.screener}}<CompanyTabs @mobile={{true}} />{{/if}}
          </div>

          <DConditionalLoadingSpinner @condition={{@controller.isLoading}}>
            {{#if @controller.model.content}}
              <DirectoryTable @controller={{@controller}} @items={{@controller.model.content}} />
              <DConditionalLoadingSpinner
                @condition={{@controller.model.loadingMore}}
              />
            {{else}}
              <DEmptyState @body={{@controller.emptyMessage}} />
              {{#if @controller.hasDirectoryFilters}}
                <DButton class="btn-default" @translatedLabel={{@controller.resetDirectoryLabel}} @action={{@controller.resetDirectoryFilters}} />
              {{/if}}
            {{/if}}
          </DConditionalLoadingSpinner>
        </div>
      </div>
    </DLoadMore>
  </section>
</template>
