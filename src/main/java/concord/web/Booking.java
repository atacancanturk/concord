package concord.web;

import java.util.UUID;
import jakarta.persistence.*;

@Entity
class Booking {
    @Id UUID id;
    @Column(updatable=false) String buyer;
    @Column(updatable=false) String supplier;
    @Column(updatable=false) String cashier;
    @Column(columnDefinition="text") String terms;
    Integer attendance;
    @Column(columnDefinition="text") String dinner;
}
