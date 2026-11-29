| Field | Details |
| --- | --- |
| Student Name | OH WAN TING |
| Programme | RSW |
| Email | ohwt-wm23@student.tarc.edu.my |
| Mobile Phone No | 016-334-6182 |
| Supervisor Name | Ms. Lehka |

# PROJECT TITLE

Smart Rental Management Mobile Application: Owner and Cleaning Service Provider Module

## ABSTRACT

Cleaning services for rental properties must often be coordinated around tenant move-in, move-out, and routine cleaning requirements. When rental-unit information, provider selection, scheduling, communication, and completion records are managed through separate platforms or communication channels, property owners have limited support for selecting suitable providers and monitoring service progress. Cleaning service providers may also experience fragmented requests, unclear instructions, and scheduling conflicts.

This project proposes the development of the Owner Module and Cleaning Service Provider Module within the Smart Rental Management Mobile Application. The Owner Module supports rental-unit-linked cleaning requests, provider browsing and recommendation, booking management, status monitoring, booking-linked communication, completion review, ratings, and cleaning-service payment status. The Cleaning Service Provider Module supports profile and availability management, request acceptance or rejection, schedule viewing, booking-status updates, communication, and the submission of completion photographs and remarks. Suitable providers are recommended using a weighted Multi-Criteria Decision Analysis approach based on availability, route distance, rating, and current workload, while booking-overlap validation is used to prevent scheduling conflicts.

The planned mobile application uses Flutter and Dart for mobile development, Riverpod for state management, Supabase for managed backend services, Stripe for cleaning-service payment processing, Firebase Cloud Messaging for background notifications, and a route-distance service for provider matching. The scope of this individual project is limited to the Owner Module and Cleaning Service Provider Module. Tenant administration, management-fee processing, utility-payment management, IoT utility monitoring, and tenant maintenance requests belong to the teammate’s modules or are outside this report.

## PROBLEM

### Problem 1 Lack of an Integrated Cleaning-Service Booking and Matching Mechanism

Property owners often need cleaning services to prepare rental units before new tenant occupancy, conduct routine maintenance, or clean units after tenant move-out. However, existing rental management systems and cleaning service platforms operate separately. Property owners are required to switch between rental management applications and external cleaning service platforms, such as Maideasy, to arrange cleaning services. This fragmented process increases the time and effort required to manage rental-related activities and may result in inconsistencies between rental schedules and cleaning appointments.

Research on service-sharing platforms identifies the matching of heterogeneous service demands with suitable service-provider capacity as an important operational challenge that requires effective platform-level coordination (Lin et al., 2021). Studies of attended home-delivery and service systems also demonstrate that service assignment, scheduling, and routing decisions are closely interconnected (Cordeau et al., 2023).

From the property owner’s perspective, the lack of integration makes it difficult to coordinate cleaning services with rental schedules, which may result in delays and inefficient property management. From the cleaning service provider’s perspective, job requests are often received through different communication channels, making it difficult to manage service requests and scheduling efficiently. As a result, both parties face challenges in coordinating cleaning activities effectively. As rental management and cleaning service operations are closely related, the absence of an integrated platform creates inefficiencies in service coordination and information management. Therefore, there is a need for a centralized system that integrates rental management and cleaning-service booking within a single platform to improve operational efficiency, scheduling accuracy, and user convenience.

### Problem 2:  Lack of Centralized Service-Lifecycle Tracking, Communication, and Proof of Completion

Property owners and cleaning service providers often rely on multiple communication channels, such as WhatsApp and phone calls, to manage cleaning-service requests and updates. Without an integrated platform, important service details such as cleaning instructions, booking confirmations, job updates, and completion status may be lost, delayed, or misunderstood.

Information communicated by service providers can influence how users evaluate providers and make decisions on sharing-economy service platforms (Cheng et al., 2024). This highlights the importance of presenting accurate and consistent provider and service information through a centralized platform.

Property owners also face difficulties in monitoring whether a cleaning task has been accepted, started, completed, or delayed, making it challenging to track service progress effectively. In addition, owners may lack proper proof of completion, such as service remarks or photographic evidence after the cleaning task has been performed. From the cleaning service provider’s perspective, scattered information and unclear instructions may lead to confusion regarding the cleaning location, task requirements, scheduled date and time, and expected service outcomes.

The absence of a centralized system makes it difficult to maintain accurate service records and monitor job progress, resulting in reduced operational efficiency and service quality. Therefore, a centralized platform is needed to manage service information, track task status in real time, and maintain complete service records between property owners and cleaning service providers.

### Problem 3: Poor Scheduling Coordination Between Property Owners and Cleaning Service Providers

Cleaning services in rental properties often need to be arranged according to tenant move-in dates, move-out dates, available time slots, and the availability of cleaning service providers. However, without a structured scheduling system, property owners typically coordinate cleaning appointments manually, making it difficult to synchronize the schedules of all parties involved. This may result in time conflicts, missed appointments, last-minute schedule changes, and delays in preparing rental units for occupancy.

Research on home-service operations demonstrates that routing and appointment scheduling are interconnected decisions, particularly when service durations are uncertain (Zhan et al., 2021). Similarly, service-sharing platforms must consider service duration, provider availability, and temporal dependencies when matching service demand with available providers (Lin et al., 2021). A broader review of attended home-service problems also identifies scheduling and service coordination as important operational considerations (Cordeau et al., 2023).

From the property owner’s perspective, manual scheduling increases the effort required to coordinate cleaning services while ensuring that the property is ready on time. From the cleaning service provider’s perspective, the lack of a centralized scheduling system makes it difficult to organize work schedules efficiently and manage multiple service appointments. Consequently, poor scheduling coordination reduces operational efficiency and may affect the quality and timeliness of cleaning services. Therefore, a structured scheduling system is required to coordinate provider availability, requested service times, and cleaning appointments, ensuring that cleaning services are delivered at an appropriate time.

Cordeau, J.-F., Iori, M., & Vezzali, D. (2023). A survey of attended home delivery and service problems with a focus on applications. 4OR, 21(4), 547–583. https://doi.org/10.1007/s10288-023-00556-2

Lin, M., Ma, L., & Ying, C. (2021). Matching daily home health-care demands with supply in service-sharing platforms. Transportation Research Part E: Logistics and Transportation Review, 145, Article 102177. https://doi.org/10.1016/j.tre.2020.102177

Zhan, Y., Wang, Z., & Wan, G. (2021). Home service routing and appointment scheduling with stochastic service times. European Journal of Operational Research, 288(1), 98–110. https://doi.org/10.1016/j.ejor.2020.05.037

Cheng, K.-T., Hsu, J. S.-C., Yepuru, P., & Wang, S.-J. (2024). Signals that sharing economy service providers should send out: The case of Codementor. Asia Pacific Management Review, 29(3), 263–272. https://doi.org/10.1016/j.apmrv.2023.12.002

## SOLUTION

### Objective 1:  Integrated Cleaning-Service Booking and Provider Matching

To develop an integrated cleaning-service booking and provider-matching mechanism that enables Property Owners to request and manage cleaning services within the rental-management platform. The Owner Module will allow Property Owners to browse Cleaning Service Provider profiles, submit rental-unit-linked cleaning requests, review provider information, and manage cleaning bookings within the same application. The system will filter providers according to mandatory eligibility conditions and apply a weighted MCDA method based on availability, distance, rating, and current workload to recommend suitable providers. Property Owners can then review the ranked recommendations and select an appropriate provider.

### Objective 2: Service-Lifecycle Tracking, Communication, and Completion Evidence

To develop a service-fulfilment and monitoring mechanism that supports booking-status tracking, centralized communication, completion evidence, payment monitoring, and service evaluation. Cleaning Service Providers will be able to review and respond to incoming requests, update bookings through authorized lifecycle states, and communicate with Property Owners through booking-linked conversations. Before marking a service as completed, the provider will submit before-and-after photographs and completion remarks. Property Owners will be able to monitor booking progress and status history, review the completion evidence, initiate the cleaning-service payment after completion, view its payment status, and submit a numerical rating with an optional written review.

### Objective 3: Provider Availability and Scheduling Coordination

To develop an availability and scheduling mechanism that coordinates cleaning-service appointments and prevents conflicting bookings. Cleaning Service Providers will be able to define and update their weekly availability schedules, including available time slots and unavailable dates. When a Property Owner requests a cleaning service, the system will evaluate the requested date, time, and duration against the selected provider’s availability and existing active bookings. Booking-overlap validation will be performed before the request is accepted to reduce scheduling conflicts. A submitted booking will remain Pending until the selected Cleaning Service Provider reviews and accepts it.

## TARGET MARKET

### Target Audience 1: Property Owners

Property Owners are the primary users of the Owner Module. They will use the application to manage rental-unit information relevant to cleaning activities, browse and review Cleaning Service Providers, request cleaning services, receive provider recommendations, monitor booking status, communicate with the assigned provider, review completion evidence, make cleaning-service payments, and submit ratings and reviews.

### Target Audience 2: Cleaning Service Providers

Cleaning Service Providers are the primary users of the Cleaning Service Provider Module. They will use the application to manage their profiles and availability schedules, review incoming requests, accept or decline requests, view assigned work, communicate with Property Owners, update booking status, submit completion photographs and remarks, and view cleaning-payment status.

### Target Audience 3: Users within the Collaborative Application

Tenants and Property Management Agency Representatives are stakeholders in the broader Smart Rental Management Mobile Application. However, their detailed functions are handled through the Tenant and Admin modules developed by the other project member. They are included only to explain the context of the combined application and are not presented as users of the author-developed modules.

## COMPETITION / CONTRIBUTION

| Feature/ Aspect | EasyRenz | Maideasy | TenantCloud | Proposed application |
| --- | --- | --- | --- | --- |
| Rental Payment Tracking | ✓ | × | ✓ | ✓ |
| Tenant Management | ✓ | × | ✓ | ✓ |
| Maintenance Request | ✓ | × | ✓ | ✓ |
| Cleaning Service Integration | × | ✓ | × | ✓ |
| Automated Fee Calculation | × | × | × | ✓ |
| IoT-Based Utility Monitoring | × | × | × | ✓ |
| Owner + Tenant dual module | ✓ | × | ✓ | ✓ |
| Centralized communication | × | × | × | ✓ |

Existing applications such as EasyRenz, Maideasy, and TenantCloud provide different services within the rental and home-service domains. EasyRenz primarily supports property and tenant management, rental collection, maintenance management, and smart-device integration. Maideasy focuses on on-demand home-cleaning services, including service selection, booking management, payment, notifications, and communication with cleaning personnel. TenantCloud provides property and tenant management, online rent collection, maintenance coordination, communication, and access to service professionals.

Although these applications provide relevant functions, they have different primary purposes. EasyRenz and TenantCloud mainly focus on broader rental and property-management activities, whereas Maideasy primarily operates as a dedicated cleaning-service platform. Consequently, property owners may still need to use separate systems when coordinating rental-unit information with cleaning-service requests and provider-selection activities.

Within the assigned project scope, the proposed Smart Rental Management Mobile Application integrates rental-unit-linked cleaning-service booking with the Property Owner and Cleaning Service Provider modules. Property Owners can submit cleaning requests, review recommended providers, manage bookings, monitor service progress, communicate with the assigned provider, examine completion evidence, make cleaning-service payments, and submit ratings and reviews. Cleaning Service Providers can manage their profiles and availability, respond to requests, update booking states, communicate with owners, submit completion evidence, and view payment status.

The main contribution is the integration of cleaning-service coordination with relevant rental-unit information. The system applies a weighted MCDA method to recommend providers based on availability, distance, rating, and current workload. It also performs availability and booking-overlap validation, maintains booking-status history, restricts communication to booking participants, and records before-and-after photographs and completion remarks. These functions provide a focused workflow for coordinating cleaning services between Property Owners and Cleaning Service Providers within the collaborative rental-management application.

The proposed system contributes to multiple stakeholders and the wider community in the following ways:

### Property Owners

Property Owners benefit from centralized cleaning-service coordination by being able to submit rental-unit-linked requests, review recommended providers, manage bookings, monitor service progress, communicate with assigned providers, review completion evidence, make cleaning-service payments, and submit ratings and reviews. These functions may reduce manual coordination and improve the transparency of cleaning-service activities.

### Cleaning Service Providers

Cleaning Service Providers gain centralized access to cleaning requests and tools for managing their profiles, service capabilities, availability schedules, assigned bookings, and service progress. They can respond to requests, communicate with Property Owners, submit completion evidence, and monitor payment status, supporting more organized service delivery.

### Tenants as Indirect Beneficiaries

Although the assigned modules do not provide tenant-facing functions, tenants may benefit indirectly from better-coordinated cleaning services and the more timely preparation of rental units before occupancy or after a previous tenant moves out.

### Community and Society

The proposed system supports digital service coordination by connecting Property Owners and Cleaning Service Providers through a centralized platform. It reduces reliance on fragmented communication channels, improves the visibility of local cleaning-service requests, and promotes more structured and accountable service delivery

## MILESTONES

### Proposed Development Model / Research Method : Agile

The project applies an Agile, iterative and incremental development approach informed by selected Scrum practices. Development work is organised into time-boxed iterations containing planned requirements, design activities, implementation tasks, integration work, and testing. Supervisor feedback, questionnaire evidence, prototype evaluation, and technical findings may be used to refine the requirements and design between iterations.

The project does not claim to implement the complete Scrum framework. The author and teammate perform the main development responsibilities, while the supervisor acts as an academic stakeholder who reviews progress and project artefacts. No dedicated Scrum Master is appointed, and formal Daily Scrum meetings are not conducted. Instead, the student team coordinates its work through project-specific communication and biweekly supervisor meetings. The approach is therefore described as an adapted Scrum-based Agile approach.

This methodology is suitable because the Owner, Cleaning Service Provider, Admin, and Tenant modules are developed separately but contain shared data and integration dependencies. It also allows provider matching, availability validation, booking-state control, communication, completion evidence, payment integration, and interface designs to be developed and evaluated incrementally.

### Project Schedule:

| ACTIVITIES | EXPECTED OUTCOME | COMPLETION DATE |
| --- | --- | --- |
| Approach & request supervisor approval | Supervisor assigned and approved | 27/02/2026 |
| Check available project titles and discuss with supervisor | Suitable project title confirmed | 15/03/2026 |
| Submit Project Proposal (Form 1, Form 2 & Form 3) | Proposal successfully submitted | 10/04/2026 |
| Proposal moderation | Proposal approved after moderation | 12/04/2026 |
| Submit Chapter 1: Introduction | Introduction chapter completed | 20/06/2026 |
| Submit Chapter 2: Research Background | Research background completed | 10/07/2026 |
| Submit Chapter 3: Methodology & Requirement Analysis | Methodology and requirements finalized | 24/07/2026 |
| Submit Chapter 4: System Design | System design completed | 14/08/2026 |
| Submit Project 1 Portfolio (Individual) | Portfolio and progress report submitted | 04/09/2026 |
| Initial System Preview with Supervisor | Initial system demonstrated | 11/09/2026 |
| Final system testing with supervisor and moderator | System fully tested and evaluated | 26/11/2026 |
| Finalize report and documentation | Complete report ready for submission | 06/12/2026 |
| Submission of Draft FYP Report | Draft report submitted | 06/12/2026 |
| Submission of Final FYP Report | Final report submitted | 11/12/2026 |
| Submit final project and source code | Complete project submitted | 11/12/2026 |

## REFERENCES

Cordeau, J.-F., Iori, M., & Vezzali, D. (2023). A survey of attended home delivery and service problems with a focus on applications. 4OR, 21(4), 547–583. https://doi.org/10.1007/s10288-023-00556-2

Lin, M., Ma, L., & Ying, C. (2021). Matching daily home health-care demands with supply in service-sharing platforms. Transportation Research Part E: Logistics and Transportation Review, 145, Article 102177. https://doi.org/10.1016/j.tre.2020.102177

Zhan, Y., Wang, Z., & Wan, G. (2021). Home service routing and appointment scheduling with stochastic service times. European Journal of Operational Research, 288(1), 98–110. https://doi.org/10.1016/j.ejor.2020.05.037

Cheng, K.-T., Hsu, J. S.-C., Yepuru, P., & Wang, S.-J. (2024). Signals that sharing economy service providers should send out: The case of Codementor. Asia Pacific Management Review, 29(3), 263–272. https://doi.org/10.1016/j.apmrv.2023.12.002

Schwaber, K., & Sutherland, J. (2020). The Scrum guide: The definitive guide to Scrum: The rules of the game. https://scrumguides.org/docs/scrumguide/v2020/2020-Scrum-Guide-US.pdf
